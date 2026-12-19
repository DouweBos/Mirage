// Domain/Network/FramedConnection.swift
// Mirage
//
// A TCP connection that speaks MirageKit frames, sealed once the handshake has set up a channel.
// Thread-safe: video sends come from encoder threads, control from the main actor.

import Foundation
import MirageKit
import Network

nonisolated final class FramedConnection: @unchecked Sendable {
    enum Event {
        case ready
        case frame(Frame)
        case closed(Error?)
    }

    private let connection: NWConnection
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var framer = MessageFramer()
    private var channel: SecureChannel?
    /// Sealed frames that arrived before `secure(with:)`: a peer may send them in the same packet as its last handshake.
    private var held: [Frame] = []
    private var pendingBytes = 0
    private var sentTotal = 0
    private var isClosed = false
    private var isFinishing = false
    private var handler: ((Event) -> Void)?

    init(connection: NWConnection, label: String) {
        self.connection = connection
        queue = DispatchQueue(label: "dev.houwert.mirage.\(label)", qos: .userInteractive)
    }

    convenience init(endpoint: NWEndpoint, label: String) {
        self.init(connection: NWConnection(to: endpoint, using: Self.parameters()), label: label)
    }

    /// No Nagle delay, keepalives to notice a vanished peer within seconds, and Wi-Fi's video service class.
    static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 3
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.connectionTimeout = 5
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.serviceClass = .interactiveVideo
        // Lets the devices talk over a direct peer-to-peer link (as AirDrop does) when that's the better path,
        // e.g. when they're on different access points.
        parameters.includePeerToPeer = true
        return parameters
    }

    /// The peer's IP address once connected, remembered for Wake-on-LAN.
    var remoteAddress: String? {
        guard case let .hostPort(host, _) = connection.currentPath?.remoteEndpoint else { return nil }
        switch host {
        case let .ipv4(address): return "\(address)"
        // A link-local address only works with the interface it was reached on, so it keeps it.
        case let .ipv6(address): return address.isLinkLocal ? "\(address)" : "\(address)".components(separatedBy: "%").first
        case let .name(name, _): return name
        @unknown default: return nil
        }
    }

    /// Everything handed to the connection so far, for measuring what the link delivers.
    var sentBytes: Int {
        lock.withLock { sentTotal }
    }

    var isOpen: Bool {
        lock.withLock { !isClosed }
    }

    /// Bytes handed to the connection that the network stack hasn't taken yet: the send backlog.
    var backlog: Int {
        lock.withLock { pendingBytes }
    }

    func start(_ handler: @escaping (Event) -> Void) {
        lock.withLock { self.handler = handler }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.emit(.ready)
                self?.receive()
            case let .failed(error):
                self?.close(error)
            case let .waiting(error):
                // No route yet (Wi-Fi still joining); give up rather than hang, the caller retries.
                self?.close(error)
            case .cancelled:
                self?.close(nil)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    /// From here on every frame but handshakes is sealed and opened with `channel`.
    func secure(with channel: SecureChannel) {
        lock.withLock { self.channel = channel }
        // On the receive queue, so held frames come out before anything received after them.
        queue.async { [weak self] in self?.releaseHeld() }
    }

    private func releaseHeld() {
        while let frame = lock.withLock({ held.isEmpty ? nil : held.removeFirst() }) {
            do {
                emit(.frame(try open(frame)))
            } catch {
                close(error)
                return
            }
        }
    }

    func send(_ message: WireMessage) {
        guard let frame = try? Frame.control(message) else { return }
        send(frame)
    }

    func send(_ frame: Frame) {
        lock.lock()
        guard !isClosed, !isFinishing else { lock.unlock(); return }
        let outgoing: Frame
        do {
            outgoing = frame.kind == .handshake || channel == nil ? frame : try channel!.seal(frame)
        } catch {
            lock.unlock()
            close(error)
            return
        }
        let data = MessageFramer.encode(outgoing)
        pendingBytes += data.count
        sentTotal += data.count
        // Sending under the lock keeps sealed frames in nonce order.
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            lock.withLock { self.pendingBytes -= data.count }
            if let error { close(error) }
        })
        lock.unlock()
    }

    func cancel() {
        connection.cancel()
        close(nil)
    }

    /// Closes once what was already sent has gone out, so a parting notice still arrives.
    func finish() {
        lock.withLock { isFinishing = true }
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
            self?.cancel()
        })
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.cancel() }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                do {
                    for frame in try lock.withLock({ try self.framer.append(data) }) {
                        if try hold(frame) { continue }
                        emit(.frame(try open(frame)))
                    }
                } catch {
                    close(error)
                    return
                }
            }
            if let error {
                close(error)
            } else if isComplete {
                close(nil)
            } else {
                receive()
            }
        }
    }

    /// Keeps a sealed frame back until the channel exists, and anything after it so the order holds.
    private func hold(_ frame: Frame) throws -> Bool {
        try lock.withLock {
            guard frame.kind != .handshake, channel == nil || !held.isEmpty else { return false }
            guard held.count < 16 else { throw MirageError.unexpectedFrame }
            held.append(frame)
            return true
        }
    }

    private func open(_ frame: Frame) throws -> Frame {
        try lock.withLock {
            if frame.kind == .handshake {
                // Plain handshakes after the keys exist would let a peer downgrade the session.
                guard channel == nil else { throw MirageError.unexpectedFrame }
                return frame
            }
            guard channel != nil else { throw MirageError.unexpectedFrame }
            return try channel!.open(frame)
        }
    }

    private func emit(_ event: Event) {
        let handler = lock.withLock { self.handler }
        handler?(event)
    }

    private func close(_ error: Error?) {
        let handler: ((Event) -> Void)? = lock.withLock {
            guard !isClosed else { return nil }
            isClosed = true
            defer { self.handler = nil }
            return self.handler
        }
        guard let handler else { return }
        connection.cancel()
        handler(.closed(error))
    }
}
