// LinkShaper.swift
// MirageTests
//
// A loopback relay that behaves like a Wi-Fi link: limited bandwidth towards the client, delay and jitter both ways,
// and optional stalls like a phone's power saving. It stops reading when its queue is full, so the host's send queue backs up.

#if os(macOS)
import Foundation
import Network

nonisolated struct LinkProfile: Codable, Equatable, Sendable {
    var name: String
    /// Towards the client; nil is unlimited.
    var megabitsPerSecond: Double?
    var oneWayMilliseconds: Double = 0
    var jitterMilliseconds: Double = 0
    /// Every this many milliseconds the link pauses for `stallMilliseconds`.
    var stallEveryMilliseconds: Double?
    var stallMilliseconds: Double = 0
    /// Every this many milliseconds bandwidth drops to `dropToMegabitsPerSecond` for `dropMilliseconds`.
    var dropEveryMilliseconds: Double?
    var dropMilliseconds: Double = 0
    var dropToMegabitsPerSecond: Double = 0

    var isShaped: Bool { megabitsPerSecond != nil || oneWayMilliseconds > 0 || stallEveryMilliseconds != nil }

    /// Bandwidth towards the client at a moment in seconds; nil is unlimited.
    func megabitsPerSecond(at time: Double) -> Double? {
        guard let every = dropEveryMilliseconds.map({ $0 / 1000 }) else { return megabitsPerSecond }
        // The drop ends each period, so a run starts on a fair link.
        return time.truncatingRemainder(dividingBy: every) >= every - dropMilliseconds / 1000 ? dropToMegabitsPerSecond : megabitsPerSecond
    }

    static let local = LinkProfile(name: "local")
    /// A good 5 GHz link in the same room.
    static let wifi = LinkProfile(name: "wifi", megabitsPerSecond: 200, oneWayMilliseconds: 2, jitterMilliseconds: 1)
    /// Through a wall or a second access point, with a phone dozing between beacons.
    static let weakWifi = LinkProfile(name: "weak-wifi", megabitsPerSecond: 50, oneWayMilliseconds: 4, jitterMilliseconds: 3,
                                      stallEveryMilliseconds: 1000, stallMilliseconds: 40)

    /// Walking into a dead spot: a fair link that collapses to a few megabits for seconds at a time.
    static let congested = LinkProfile(name: "congested", megabitsPerSecond: 30, oneWayMilliseconds: 5, jitterMilliseconds: 2,
                                       dropEveryMilliseconds: 8000, dropMilliseconds: 3000, dropToMegabitsPerSecond: 2)

    static let all = [local, wifi, weakWifi, congested]

    static func named(_ name: String) -> LinkProfile? {
        all.first { $0.name == name }
    }
}

nonisolated final class LinkShaper: @unchecked Sendable {
    private let profile: LinkProfile
    private let targetPort: NWEndpoint.Port
    private let queue = DispatchQueue(label: "dev.houwert.mirage.bench.link", qos: .userInteractive)
    private var listener: NWListener?
    private var connections: [NWConnection] = []

    init(profile: LinkProfile, targetPort: NWEndpoint.Port) {
        self.profile = profile
        self.targetPort = targetPort
    }

    /// Returns the port the client should connect to.
    func start() async throws -> NWEndpoint.Port {
        // No Nagle on the relay's own sockets: real Wi-Fi doesn't hold small writes back, so neither may the relay.
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters, on: .any)
        self.listener = listener
        listener.newConnectionHandler = { [weak self] client in self?.relay(client) }
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port!)
                case let .failed(error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop() {
        listener?.cancel()
        connections.forEach { $0.cancel() }
        connections = []
    }

    private func relay(_ client: NWConnection) {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let host = NWConnection(host: "127.0.0.1", port: targetPort, using: NWParameters(tls: nil, tcp: tcp))
        connections += [client, host]
        client.start(queue: queue)
        host.start(queue: queue)
        Pipe(from: host, to: client, profile: profile, limitsBandwidth: true, queue: queue).run()
        Pipe(from: client, to: host, profile: profile, limitsBandwidth: false, queue: queue).run()
    }
}

/// One direction of the relay. Bytes leave in order, each chunk after its transmit time, delay and jitter.
nonisolated private final class Pipe: @unchecked Sendable {
    private let source: NWConnection
    private let destination: NWConnection
    private let profile: LinkProfile
    private let limitsBandwidth: Bool
    private let queue: DispatchQueue
    private var linkFreeAt = 0.0
    /// Drops count from here, so every run sees them at the same moments.
    private let origin = BenchClock.now()
    private var lastDelivery = 0.0
    private var queuedBytes = 0
    private var isReading = false
    /// Chunks waiting for their delivery time, in order. One timer drains them: separate timers could fire out of order.
    private var pending: [(at: Double, data: Data)] = []
    private var isDrainScheduled = false
    private lazy var drainTimer: DispatchSourceTimer = {
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.setEventHandler { [weak self] in self?.drain() }
        timer.schedule(deadline: .distantFuture)
        timer.resume()
        return timer
    }()
    private var random = SplitMix(seed: 7)
    /// Roughly a socket buffer plus an access point's queue: past this the sender has to wait.
    private let maximumQueue = 256 * 1024

    init(from source: NWConnection, to destination: NWConnection, profile: LinkProfile, limitsBandwidth: Bool, queue: DispatchQueue) {
        self.source = source
        self.destination = destination
        self.profile = profile
        self.limitsBandwidth = limitsBandwidth
        self.queue = queue
    }

    func run() { read() }

    private func read() {
        guard !isReading, queuedBytes < maximumQueue else { return }
        isReading = true
        source.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, isComplete, error in
            isReading = false
            if let data, !data.isEmpty { schedule(data) }
            if isComplete || error != nil {
                destination.cancel()
                return
            }
            read()
        }
    }

    private func schedule(_ data: Data) {
        let now = BenchClock.now()
        var start = max(now, linkFreeAt)
        if let every = profile.stallEveryMilliseconds.map({ $0 / 1000 }) {
            let phase = start.truncatingRemainder(dividingBy: every)
            let stall = profile.stallMilliseconds / 1000
            if phase < stall { start += stall - phase }
        }
        let transmit = limitsBandwidth ? profile.megabitsPerSecond(at: start - origin).map { Double(data.count * 8) / ($0 * 1_000_000) } ?? 0 : 0
        linkFreeAt = start + transmit
        let jitter = profile.jitterMilliseconds / 1000 * Double(random.next() % 1000) / 1000
        let delivery = max(lastDelivery, linkFreeAt + profile.oneWayMilliseconds / 1000 + jitter)
        lastDelivery = delivery
        queuedBytes += data.count
        pending.append((delivery, data))
        scheduleDrain()
    }

    /// A strict timer with almost no leeway: a plain asyncAfter may fire late, adding delay the link doesn't have.
    private func scheduleDrain() {
        guard !isDrainScheduled, let next = pending.first else { return }
        isDrainScheduled = true
        drainTimer.schedule(deadline: .now() + max(0, next.at - BenchClock.now()), leeway: .microseconds(50))
    }

    private func drain() {
        isDrainScheduled = false
        let now = BenchClock.now()
        while let first = pending.first, first.at <= now {
            pending.removeFirst()
            let count = first.data.count
            destination.send(content: first.data, completion: .contentProcessed { [self] _ in
                queue.async {
                    self.queuedBytes -= count
                    self.read()
                }
            })
        }
        scheduleDrain()
    }
}
#endif
