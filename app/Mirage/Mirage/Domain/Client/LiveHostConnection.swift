// Domain/Client/LiveHostConnection.swift
// Mirage
//
// The client's session with a Mac: connect, handshake, pair if needed, then route control, video and audio.

import Foundation
import MirageKit
import Network

final class LiveHostConnection: HostConnectionProtocol {
    private let router: VideoRouter
    private let audio: AudioPlayer
    private let identity: DeviceIdentity
    private let trust = TrustStore(key: MiragePreferences.Key.pairedHosts)
    private var connection: FramedConnection?
    private var race: ConnectionRace?
    private var handshake: HandshakeResult?
    private var inbox: [Result<Frame, Error>] = []
    private var waiter: CheckedContinuation<Frame, Error>?
    private var isStreaming = false
    private var lastNotice: String?
    private var connectingKind: HostEndpoint.Kind?
    private var continuation: AsyncStream<SessionEvent>.Continuation?
    private var stream: AsyncStream<SessionEvent>?

    init(router: VideoRouter, audio: AudioPlayer, identity: DeviceIdentity = KeychainIdentityStore().identity()) {
        self.router = router
        self.audio = audio
        self.identity = identity
    }

    var pairedHosts: [HostEndpoint] {
        trust.peers.map {
            HostEndpoint(id: $0.id, name: $0.name, isPaired: true, macAddresses: $0.macAddresses, lastAddress: $0.lastAddress,
                         kind: $0.kind.flatMap(HostEndpoint.Kind.init(rawValue:)))
        }
    }

    func connect(to host: HostEndpoint) async throws -> ConnectStage {
        disconnect()
        let service = host.serviceName.map { NWEndpoint.service(name: $0, type: MirageService.bonjourType, domain: "local.", interface: nil) }
        let address = host.lastAddress.map {
            NWEndpoint.hostPort(host: NWEndpoint.Host($0), port: NWEndpoint.Port(rawValue: MirageService.port)!)
        }
        let endpoints = [service, address].compactMap { $0 }
        guard !endpoints.isEmpty else { throw MirageError.hostUnreachable(name: host.name) }
        (stream, continuation) = AsyncStream.makeStream(of: SessionEvent.self)
        connectingKind = host.kind
        do {
            return try await connect(over: endpoints, host: host)
        } catch MirageError.handshakeFailed where endpoints.count > 1 && service != nil {
            // Another Mac took the remembered address; Bonjour finds this one by name.
            return try await connect(over: [service!], host: host)
        } catch {
            disconnect()
            throw error
        }
    }

    /// Races the endpoints and authenticates over the first one ready.
    private func connect(over endpoints: [NWEndpoint], host: HostEndpoint) async throws -> ConnectStage {
        connection?.cancel()
        connection = nil
        handshake = nil
        inbox = []
        lastNotice = nil
        let race = ConnectionRace()
        self.race = race
        let router = router, audio = audio
        let framed = try await race.first(of: endpoints, label: "client") { [weak self] framed, event in
            // Media stays off the main actor; only control messages hop over.
            if case let .frame(frame) = event {
                if frame.kind == .video, let packet = try? VideoPacket(decoding: frame.payload) { router.deliver(packet); return }
                if frame.kind == .audio, let packet = try? AudioPacket(decoding: frame.payload) { audio.play(packet); return }
            }
            DispatchQueue.main.async { self?.receive(event, from: framed) }
        }
        guard self.race === race else {
            framed.cancel()
            throw CancellationError()
        }
        self.race = nil
        connection = framed
        // A close that arrived before `connection` was set was dropped by `receive`.
        guard framed.isOpen else { throw MirageError.hostUnreachable(name: host.name) }
        return try await authenticate(framed, host: host)
    }

    func pair(code: PairingCode) async throws -> ConnectStage {
        guard let handshake, let connection else { throw MirageError.unexpectedFrame }
        do {
            var pairing = ClientPairing(code: code, sessionID: handshake.sessionID)
            connection.send(pairing.start())
            var isComplete = false
            while !isComplete {
                let message = try await nextMessage(timeout: .seconds(10))
                if case .goodbye = message { throw lastNotice.map(MirageError.rejected) ?? MirageError.pairingRejected }
                if case let .notice(text) = message { lastNotice = text; continue }
                let outcome = try pairing.receive(message)
                outcome.replies.forEach(connection.send)
                isComplete = outcome.isComplete
            }
            trust.trust(TrustedPeer(publicKey: handshake.peerIdentityKey, name: handshake.peerName, pairedAt: Date()))
            return try await finishSetup(connection)
        } catch {
            disconnect()
            throw error
        }
    }

    func events() -> AsyncStream<SessionEvent> {
        stream ?? AsyncStream { $0.finish() }
    }

    func send(_ message: WireMessage) {
        connection?.send(message)
    }

    func sendFile(at url: URL, name: String) async throws {
        guard let framed = connection else { throw MirageError.rejected("Not connected to a Mac.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let total = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        let transfer = UUID()
        var offset: UInt64 = 0
        repeat {
            let data = try handle.read(upToCount: FileChunk.maximumLength) ?? Data()
            // The file shrank while sending; what's left can't be trusted.
            if data.isEmpty, offset < total { throw CocoaError(.fileReadCorruptFile) }
            framed.send(.fileChunk(FileChunk(transfer: transfer, name: name, offset: offset, totalSize: total, data: data)))
            offset += UInt64(data.count)
            while framed.backlog > 4 * FileChunk.maximumLength {
                guard connection === framed else { throw MirageError.rejected("Lost the connection to the Mac.") }
                try await Task.sleep(for: .milliseconds(20))
            }
            if offset < total, connection !== framed { throw MirageError.rejected("Lost the connection to the Mac.") }
        } while offset < total
    }

    func disconnect() {
        race?.cancel()
        race = nil
        router.setKeyframeRequester(nil)
        audio.stop()
        if let connection {
            connection.send(.goodbye)
            connection.finish()
        }
        connection = nil
        handshake = nil
        isStreaming = false
        lastNotice = nil
        inbox = []
        waiter?.resume(throwing: CancellationError())
        waiter = nil
        continuation?.finish()
        continuation = nil
    }

    func forget(hostID: String) {
        trust.remove(fingerprint: hostID)
    }

    /// Sends the magic packet by broadcast and to the last known address; a Bonjour sleep proxy also wakes on connect.
    func wake(_ host: HostEndpoint) {
        let packets = host.macAddresses.compactMap(WakeOnLAN.magicPacket(macAddress:))
        guard !packets.isEmpty else { return }
        let targets = ["255.255.255.255"] + (host.lastAddress.map { [$0] } ?? [])
        for target in targets {
            let udp = NWConnection(host: NWEndpoint.Host(target), port: 9, using: .udp)
            udp.start(queue: .global(qos: .utility))
            for packet in packets { udp.send(content: packet, completion: .idempotent) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { udp.cancel() }
        }
    }

    // MARK: Setup

    private func authenticate(_ framed: FramedConnection, host: HostEndpoint) async throws -> ConnectStage {
        var exchange = ClientHandshake(identity: identity, deviceName: DeviceProfile.current().deviceName,
                                       trustsHostKey: { [trust] in trust.trusts($0) })
        framed.send(.handshake(try exchange.hello()))
        let reply = try await nextFrame(timeout: .seconds(10))
        guard reply.kind == .handshake else { throw MirageError.unexpectedFrame }
        let (reveal, result) = try exchange.receive(hostHelloData: reply.payload)
        // Bonjour said which key this Mac has; a different one means an impostor or a reset Mac.
        if host.isPaired, result.peerFingerprint != host.id { throw MirageError.handshakeFailed }
        framed.send(.handshake(reveal))
        framed.secure(with: result.channel)
        handshake = result
        return result.needsPairing ? .needsCode : try await finishSetup(framed)
    }

    private func finishSetup(_ framed: FramedConnection) async throws -> ConnectStage {
        framed.send(.hello(DeviceProfile.current()))
        var info: HostInfo?
        var displays: [DisplayInfo]?
        var notices: [String] = []
        var pointer: PointerPosition?
        while info == nil || displays == nil {
            switch try await nextMessage(timeout: .seconds(10)) {
            case let .welcome(welcome): info = welcome
            case let .displays(list): displays = list
            case let .notice(text): notices.append(text)
            case let .pointer(position): pointer = position
            case let .ping(sentAt): framed.send(.pong(sentAt: sentAt))
            case .goodbye: throw MirageError.rejected(notices.last ?? "The Mac closed the connection.")
            default: break
            }
        }
        if let info { remember(info, reachedAt: framed.remoteAddress) }
        isStreaming = true
        router.setKeyframeRequester { [weak framed] channel in framed?.send(.requestKeyframe(channel: channel)) }
        notices.forEach { continuation?.yield(.notice($0)) }
        // Opens on the display the Mac's pointer is on.
        if let pointer { continuation?.yield(.pointer(pointer)) }
        // Whatever arrived while setting up comes after, in order.
        let early = inbox.compactMap { try? $0.get() }
        inbox = []
        early.forEach(route)
        return .ready(info!, displays!)
    }

    /// Keeps what the Mac said about itself, for waking it and finding it again.
    private func remember(_ info: HostInfo, reachedAt address: String?) {
        guard let handshake else { return }
        trust.update(fingerprint: handshake.peerFingerprint) { peer in
            peer.name = info.hostName
            peer.macAddresses = info.macAddresses
            if let address { peer.lastAddress = address }
            if let kind = connectingKind { peer.kind = kind.rawValue }
        }
    }

    private func nextMessage(timeout: Duration) async throws -> WireMessage {
        try await nextFrame(timeout: timeout).message()
    }

    private func nextFrame(timeout: Duration) async throws -> Frame {
        if !inbox.isEmpty { return try inbox.removeFirst().get() }
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled, let self, let waiter else { return }
            self.waiter = nil
            waiter.resume(throwing: MirageError.rejected("The Mac didn't answer in time."))
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { waiter = $0 }
    }

    // MARK: Receiving

    private func receive(_ event: FramedConnection.Event, from framed: FramedConnection) {
        guard framed === connection else { return }
        switch event {
        case .ready:
            break
        case let .frame(frame):
            if isStreaming {
                route(frame)
            } else if let waiter {
                self.waiter = nil
                waiter.resume(returning: frame)
            } else {
                inbox.append(.success(frame))
            }
        case let .closed(error):
            let reason = error.map { _ in "Lost the connection to the Mac." }
            if let waiter {
                self.waiter = nil
                waiter.resume(throwing: lastNotice.map(MirageError.rejected) ?? MirageError.rejected(reason ?? "The Mac closed the connection."))
            } else if !isStreaming {
                inbox.append(.failure(MirageError.rejected(lastNotice ?? reason ?? "The Mac closed the connection.")))
            }
            continuation?.yield(.closed(reason))
            continuation?.finish()
            continuation = nil
            connection = nil
            isStreaming = false
        }
    }

    private func hostSaidGoodbye() {
        continuation?.yield(.closed(nil))
        continuation?.finish()
        continuation = nil
        isStreaming = false
        connection?.cancel()
        connection = nil
    }

    private func route(_ frame: Frame) {
        guard let message = try? frame.message() else { return }
        if let event = Self.passThrough(message) { continuation?.yield(event); return }
        switch message {
        case let .streamEnded(channel, reason):
            continuation?.yield(.streamEnded(channel: channel))
            if let reason { continuation?.yield(.notice(reason)) }
        case let .notice(text):
            lastNotice = text
            continuation?.yield(.notice(text))
        case let .ping(sentAt): connection?.send(.pong(sentAt: sentAt))
        case let .pong(sentAt): continuation?.yield(.roundTrip((Date().timeIntervalSinceReferenceDate - sentAt) * 1000))
        case .goodbye: hostSaidGoodbye()
        default: break
        }
    }

    /// Messages that become session events as they are.
    private static func passThrough(_ message: WireMessage) -> SessionEvent? {
        switch message {
        case let .displays(displays): .displays(displays)
        case let .streamStarted(description): .streamStarted(description)
        case let .clipboard(item): .clipboard(item)
        case let .pointer(position): .pointer(position)
        default: nil
        }
    }
}
