// Domain/Host/HostSession.swift
// Mirage
//
// One connection from an iPhone or iPad: handshake, pairing if needed, then streams, input and clipboard.

#if os(macOS)
import CoreGraphics
import Foundation
import MirageKit
import OSLog

final class HostSession {
    private enum Stage {
        case handshaking
        case awaitingReveal
        case pairing(HostPairing)
        case authenticated
        case active
        case closed
    }

    let id = UUID()
    private let log = Logger(subsystem: "dev.houwert.mirage", category: "session")
    private let connection: FramedConnection
    private let services: HostServices
    private let trust: TrustStore
    private weak var server: HostServer?
    private var handshake: HostHandshake
    private var stage = Stage.handshaking
    private var peerKey = Data()
    private var clientInfo: ClientInfo?
    private var streams: [UInt8: DisplayStream] = [:]
    private var audio: AudioCaptureSource?
    private var pingTask: Task<Void, Never>?
    private let meter = LinkMeter()
    private var pointerTask: Task<Void, Never>?
    private var followTask: Task<Void, Never>?
    private let files = FileReceiver()
    private let virtualDisplays = VirtualDisplayManager()
    private var displays: [DisplayInfo] = []
    /// Read on the network queue, where input is injected without waiting for the main actor.
    private let acceptsInput = LockedFlag()

    private(set) var clientName = "iPhone or iPad"

    init(connection: FramedConnection, services: HostServices, trust: TrustStore, server: HostServer) {
        self.connection = connection
        self.services = services
        self.trust = trust
        self.server = server
        handshake = HostHandshake(identity: services.identity, hostName: services.hostName,
                                  trustsClientKey: { [trust] in trust.trusts($0) })
    }

    var clientFingerprint: String { DeviceIdentity.fingerprint(of: peerKey) }
    var streamCount: Int { streams.count }

    func start() {
        let input = services.input
        let acceptsInput = acceptsInput
        connection.start { [weak self] event in
            // Input skips the main actor: a busy menu bar shouldn't add latency to the pointer.
            if case let .frame(frame) = event, frame.kind == .control, acceptsInput.value,
               case let .input(inputEvent)? = try? frame.message() {
                input.post(inputEvent)
                return
            }
            DispatchQueue.main.async { self?.handle(event) }
        }
        // A connection that never finishes the handshake shouldn't hold a slot.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard let self, case .handshaking = stage else { return }
            close(notice: nil)
        }
    }

    func send(_ message: WireMessage) {
        connection.send(message)
    }

    /// Says why, then closes; the client shows the notice.
    func close(notice: String?) {
        log.notice("closing \(self.clientName, privacy: .public): \(notice ?? "no notice", privacy: .public)")
        if let notice { connection.send(.notice(notice)) }
        connection.send(.goodbye)
        connection.finish()
        tearDown()
    }

    func displaysChanged(_ displays: [DisplayInfo]) {
        guard case .active = stage else { return }
        self.displays = displays
        send(.displays(displays))
        // A stream whose display went away ends; the client picks another.
        for (channel, stream) in streams where !displays.contains(where: { $0.id == stream.displayID }) {
            stopStream(channel, reason: "The display was disconnected.")
        }
    }

    // MARK: Events

    private func handle(_ event: FramedConnection.Event) {
        switch event {
        case .ready:
            break
        case let .frame(frame):
            do {
                try handle(frame)
            } catch {
                log.error("frame failed in \(String(describing: self.stage), privacy: .public): \(error, privacy: .public)")
                close(notice: (error as? LocalizedError)?.errorDescription)
            }
        case let .closed(error):
            log.notice("connection closed in \(String(describing: self.stage), privacy: .public): \(String(describing: error), privacy: .public)")
            tearDown()
        }
    }

    private func handle(_ frame: Frame) throws {
        switch stage {
        case .handshaking: try receiveHello(frame)
        case .awaitingReveal: try receiveReveal(frame)
        case let .pairing(pairing): try receivePairing(frame, pairing: pairing)
        case .authenticated: try receiveClientHello(try frame.message())
        case .active: try handle(try frame.message())
        case .closed: break
        }
    }

    private func receiveHello(_ frame: Frame) throws {
        guard frame.kind == .handshake else { throw MirageError.unexpectedFrame }
        let reply = try handshake.receive(clientHelloData: frame.payload)
        clientName = handshake.clientName ?? clientName
        if let key = handshake.clientIdentityKey, !trust.trusts(key), let reason = server?.admitPairing(self) {
            log.notice("refused pairing \(self.clientName, privacy: .public): \(reason, privacy: .public)")
            connection.send(.handshake(try HandshakeMessage.rejected(reason: reason).encoded()))
            connection.finish()
            tearDown()
            return
        }
        connection.send(.handshake(reply))
        stage = .awaitingReveal
    }

    private func receiveReveal(_ frame: Frame) throws {
        guard frame.kind == .handshake else { throw MirageError.unexpectedFrame }
        let result = try handshake.receive(revealData: frame.payload)
        peerKey = result.peerIdentityKey
        connection.secure(with: result.channel)
        if result.needsPairing, let server {
            let code = server.beginPairing(self, deviceName: clientName)
            stage = .pairing(HostPairing(code: code, sessionID: result.sessionID))
        } else {
            stage = .authenticated
        }
    }

    private func receivePairing(_ frame: Frame, pairing: HostPairing) throws {
        var pairing = pairing
        let outcome: (replies: [WireMessage], isComplete: Bool)
        do {
            outcome = try pairing.receive(try frame.message())
        } catch {
            close(notice: MirageError.pairingRejected.errorDescription)
            return
        }
        outcome.replies.forEach(send)
        guard outcome.isComplete else {
            stage = .pairing(pairing)
            return
        }
        stage = .authenticated
        server?.pairingFinished(self, peer: TrustedPeer(publicKey: peerKey, name: clientName, pairedAt: Date()))
    }

    private func receiveClientHello(_ message: WireMessage) throws {
        guard case let .hello(info) = message else { throw MirageError.unexpectedFrame }
        clientInfo = info
        clientName = info.deviceName
        stage = .active
        acceptsInput.value = true
        let permissions = services.permissions.current()
        send(.welcome(HostInfo(hostName: services.hostName, macAddresses: services.macAddresses,
                               canCaptureScreen: permissions.canCaptureScreen || services.usesTestPattern,
                               canControlInput: permissions.canControlInput)))
        server?.activate(self)
        startPinging()
        startPointerReports()
        if !permissions.isComplete && !services.usesTestPattern {
            send(.notice("Mirage Host needs Screen Recording and Accessibility access. Open its menu on the Mac to allow them."))
        }
    }

    private func handle(_ message: WireMessage) throws {
        switch message {
        case let .subscribe(request): startStream(request)
        case let .unsubscribe(channel): stopStream(channel, reason: nil)
        case let .requestKeyframe(channel): streams[channel]?.requestKeyframe()
        case let .input(event): services.input.post(event)
        case .setAudio, .setCurtain: applySetting(message)
        case .requestVirtualDisplay, .releaseVirtualDisplay, .moveFocusedWindow, .followFocus: handleVirtualDisplay(message)
        case .clipboard, .fileChunk: receiveTransfer(message)
        case .ping, .pong: handleTiming(message)
        case .goodbye: tearDown()
        default: throw MirageError.unexpectedFrame
        }
    }

    private func receiveTransfer(_ message: WireMessage) {
        switch message {
        case let .clipboard(item): services.clipboard.write(item)
        case let .fileChunk(chunk):
            do {
                if let saved = try files.receive(chunk) { send(.notice("Saved \(saved.lastPathComponent) to Downloads on the Mac.")) }
            } catch {
                send(.notice("Couldn't save \(chunk.name) on the Mac."))
            }
        default: break
        }
    }

    private func applySetting(_ message: WireMessage) {
        switch message {
        case let .setAudio(enabled): setAudio(enabled)
        case let .setCurtain(drawn): services.curtain.draw(drawn, for: id)
        default: break
        }
    }

    private func handleTiming(_ message: WireMessage) {
        switch message {
        case let .ping(sentAt): send(.pong(sentAt: sentAt))
        case let .pong(sentAt): measured(meter.ponged(sentAt: sentAt))
        default: break
        }
    }

    private func handleVirtualDisplay(_ message: WireMessage) {
        switch message {
        case let .requestVirtualDisplay(request):
            if virtualDisplays.create(for: request, clientName: clientName) == nil {
                send(.notice("Couldn't add a display at this device's resolution."))
            }
        case let .moveFocusedWindow(request): moveFocusedWindow(request)
        case let .followFocus(request): followFocus(request)
        default:
            followFocus(nil)
            virtualDisplays.releaseAll()
        }
    }

    /// Twice a second is quick enough after ⌘Tab and costs next to nothing while focus stays put.
    private func followFocus(_ request: VirtualDisplayRequest?) {
        followTask?.cancel()
        followTask = nil
        guard let request else { return }
        let virtualDisplays = virtualDisplays
        guard virtualDisplays.displayID ?? virtualDisplays.create(for: request, clientName: clientName) != nil else {
            send(.notice("Couldn't add a display at this device's resolution."))
            return
        }
        followTask = Task {
            while !Task.isCancelled, let display = virtualDisplays.displayID {
                FocusedWindow.follow(to: display)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// The client's display is made if missing; a new one takes a moment to appear as a screen the window can go to.
    private func moveFocusedWindow(_ request: VirtualDisplayRequest) {
        guard let display = virtualDisplays.displayID ?? virtualDisplays.create(for: request, clientName: clientName) else {
            send(.notice("Couldn't add a display at this device's resolution."))
            return
        }
        Task { [weak self] in
            for attempt in 0..<10 {
                do {
                    try FocusedWindow.move(to: display)
                    return
                } catch FocusedWindow.MoveError.displayNotReady where attempt < 9 {
                    try? await Task.sleep(for: .milliseconds(200))
                } catch FocusedWindow.MoveError.noWindow {
                    self?.send(.notice("No window is focused on the Mac."))
                    return
                } catch {
                    self?.send(.notice("Couldn't move the window. Mirage Host needs Accessibility access to move windows."))
                    return
                }
            }
        }
    }

    // MARK: Streams

    private func startStream(_ request: StreamRequest) {
        streams[request.channel]?.stop()
        guard let display = server?.currentDisplays.first(where: { $0.id == request.displayID }) else {
            send(.streamEnded(channel: request.channel, reason: "That display isn't connected anymore."))
            return
        }
        let codec: VideoPacket.Codec = (clientInfo?.codecs ?? [.h264]).first { VideoEncoder.supports($0) } ?? .h264
        let stream = DisplayStream(request: request, display: display, codec: codec, connection: connection,
                                   usesTestPattern: services.usesTestPattern)
        streams[request.channel] = stream
        stream.start { [weak self] description in
            self?.send(.streamStarted(description))
        } onFailure: { [weak self] message in
            self?.stopStream(request.channel, reason: message)
        }
        server?.sessionChanged(self)
    }

    private func stopStream(_ channel: UInt8, reason: String?) {
        guard let stream = streams.removeValue(forKey: channel) else { return }
        stream.stop()
        send(.streamEnded(channel: channel, reason: reason))
        server?.sessionChanged(self)
    }

    private func setAudio(_ enabled: Bool) {
        audio?.stop()
        audio = nil
        guard enabled, let display = server?.currentDisplays.first(where: \.isMain) ?? server?.currentDisplays.first else { return }
        let source = AudioCaptureSource(displayID: display.id, connection: connection)
        audio = source
        let connection = connection
        source.start { message in connection.send(.notice(message)) }
    }

    private func startPinging() {
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.ping()
                // Often enough to cut the bitrate within half a second of the link filling up; a ping is a few bytes.
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// Tells the client where the pointer is whenever it moves, by the client's hand or the Mac's own mouse.
    private func startPointerReports() {
        pointerTask = Task { [weak self] in
            var last: PointerPosition?
            while !Task.isCancelled {
                if let self, let location = CGEvent(source: nil)?.location,
                   let position = DisplayArrangement.locate(x: location.x, y: location.y, in: displays), position != last {
                    last = position
                    send(.pointer(position))
                }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func ping() {
        let now = Date().timeIntervalSinceReferenceDate
        meter.pinged(at: now, sentBytes: connection.sentBytes)
        send(.ping(sentAt: now))
    }

    private func measured(_ sample: LinkMeter.Sample) {
        for stream in streams.values { stream.adapt(sample) }
    }

    private func tearDown() {
        if case .closed = stage { return }
        stage = .closed
        acceptsInput.value = false
        services.input.releaseAll()
        pingTask?.cancel()
        pointerTask?.cancel()
        followTask?.cancel()
        files.cancelAll()
        streams.values.forEach { $0.stop() }
        streams = [:]
        audio?.stop()
        audio = nil
        virtualDisplays.releaseAll()
        services.curtain.draw(false, for: id)
        connection.finish()
        server?.sessionClosed(self)
    }
}

/// A Bool that's safe to read from any queue.
nonisolated final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false

    var value: Bool {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
#endif
