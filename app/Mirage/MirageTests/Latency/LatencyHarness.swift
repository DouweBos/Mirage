// LatencyHarness.swift
// MirageTests
//
// Runs the real stream end to end on this Mac: a client sends input over a sealed connection, the host draws it on a
// synthetic screen and streams it with the real encoder and bitrate policy, and the client decodes it with VideoToolbox.

#if os(macOS)
import CoreMedia
import Foundation
import MirageKit
import Network
import VideoToolbox
@testable import Mirage

nonisolated struct LatencyScenario: Sendable {
    var name: String
    var change: BenchScreen.Change
    var inputsPerSecond: Double
    /// Moving for the first number of seconds, then still for the second, over and over.
    var burst: (moving: Double, still: Double)?

    static let pointer = LatencyScenario(name: "pointer", change: .move, inputsPerSecond: 120)
    static let pause = LatencyScenario(name: "pause", change: .move, inputsPerSecond: 120, burst: (0.3, 1.3))
    static let scroll = LatencyScenario(name: "scroll", change: .scroll, inputsPerSecond: 60)
    static let typing = LatencyScenario(name: "typing", change: .type, inputsPerSecond: 8)

    static let all = [pointer, pause, scroll, typing]

    static func named(_ name: String) -> LatencyScenario? {
        all.first { $0.name == name }
    }
}

enum LatencyHarnessError: Error {
    case timedOut(String)
    case streamFailed(String)
}

@MainActor
final class LatencyHarness {
    /// A MacBook Pro's built-in display at its default scaling.
    static let display = DisplayInfo(id: 1, name: "Built-in Retina Display", pixelWidth: 4112, pixelHeight: 2658, refreshRate: 120,
                                     isMain: true)
    /// An iPad Pro 12.9-inch in landscape.
    static let request = StreamRequest(channel: 1, displayID: 1, maxPixelWidth: 2732, maxPixelHeight: 2048, maxFramesPerSecond: 120)

    private let scenario: LatencyScenario
    private let codec: VideoPacket.Codec
    private let link: LinkProfile
    private let log = LatencyLog()
    private let screen = BenchScreen(refreshRate: 120)
    private let decoder = BenchDecoder()
    private var listener: NWListener?
    private var shaper: LinkShaper?
    private var host: FramedConnection?
    private let meter = LinkMeter()
    private var client: FramedConnection?
    private var stream: DisplayStream?
    private var tasks: [Task<Void, Never>] = []

    init(scenario: LatencyScenario, link: LinkProfile, codec: VideoPacket.Codec? = nil) {
        self.scenario = scenario
        self.codec = codec ?? (VideoEncoder.supports(.hevc) ? .hevc : .h264)
        self.link = link
    }

    func run(seconds: Double) async throws -> LatencyResult {
        defer { tearDown() }
        let (hostChannel, clientChannel) = try Self.channels()
        let hostPort = try await listen(channel: hostChannel)
        var port = hostPort
        if link.isShaped {
            let shaper = LinkShaper(profile: link, targetPort: hostPort)
            self.shaper = shaper
            port = try await shaper.start()
        }
        try await connect(to: port, channel: clientChannel)
        try await waitFor("the host side", seconds: 5) { self.host != nil }
        try await startStream()
        startPinging()
        try await waitFor("the first frame", seconds: 10) { self.log.hasDecodedFrame }
        try await Task.sleep(for: .seconds(1))
        let started = BenchClock.now()
        try await driveInput(for: seconds)
        try await Task.sleep(for: .milliseconds(500))
        let codec = codec == .hevc ? "hevc" : "h264"
        let size = StreamGeometry.fit(width: Self.display.pixelWidth, height: Self.display.pixelHeight,
                                      maxWidth: Self.request.maxPixelWidth, maxHeight: Self.request.maxPixelHeight, scale: 1)
        return log.result(scenario: scenario.name, link: link, seconds: BenchClock.now() - started, codec: codec,
                          size: "\(size.width)×\(size.height)")
    }

    // MARK: Connections

    /// Both ends of a real handshake, done in memory: the benchmark measures the sealed stream, not pairing.
    private static func channels() throws -> (host: SecureChannel, client: SecureChannel) {
        var client = ClientHandshake(identity: DeviceIdentity(), deviceName: "iPad", trustsHostKey: { _ in true })
        var host = HostHandshake(identity: DeviceIdentity(), hostName: "Mac", trustsClientKey: { _ in true })
        let hostHello = try host.receive(clientHelloData: try client.hello())
        let (reveal, clientResult) = try client.receive(hostHelloData: hostHello)
        return (try host.receive(revealData: reveal).channel, clientResult.channel)
    }

    private func listen(channel: SecureChannel) async throws -> NWEndpoint.Port {
        let parameters = FramedConnection.parameters()
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters, on: .any)
        self.listener = listener
        let log = log, screen = screen, change = scenario.change
        listener.newConnectionHandler = { [weak self] connection in
            let framed = FramedConnection(connection: connection, label: "bench.host")
            framed.secure(with: channel)
            framed.start { event in
                guard case let .frame(frame) = event, let message = try? frame.message() else { return }
                switch message {
                // The input's id rides in x: the benchmark's own use of the real message.
                case let .input(.pointerMove(_, x, _)):
                    log.received(Int(x))
                    screen.apply(change, input: Int(x))
                case let .pong(sentAt):
                    let now = Date().timeIntervalSinceReferenceDate
                    Task { @MainActor in
                        guard let self else { return }
                        self.stream?.adapt(self.meter.ponged(sentAt: sentAt, now: now))
                    }
                default: break
                }
            }
            Task { @MainActor in self?.host = framed }
        }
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
            listener.start(queue: .global(qos: .userInteractive))
        }
    }

    private func connect(to port: NWEndpoint.Port, channel: SecureChannel) async throws {
        let client = FramedConnection(endpoint: .hostPort(host: "127.0.0.1", port: port), label: "bench.client")
        self.client = client
        client.secure(with: channel)
        let log = log, decoder = decoder
        decoder.onDecoded = { log.decoded(timestamp: $0) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            var isResumed = false
            client.start { event in
                switch event {
                case .ready:
                    if !isResumed { isResumed = true; continuation.resume() }
                case let .frame(frame):
                    if frame.kind == .video, let packet = try? VideoPacket(decoding: frame.payload) {
                        log.arrived(timestamp: packet.timestamp, bytes: frame.payload.count)
                        decoder.decode(packet)
                    } else if case let .ping(sentAt) = try? frame.message() {
                        client.send(.pong(sentAt: sentAt))
                    }
                case let .closed(error):
                    if !isResumed { isResumed = true; continuation.resume(throwing: error ?? LatencyHarnessError.timedOut("connecting")) }
                }
            }
        }
    }

    // MARK: Stream

    private func startStream() async throws {
        guard let host else { return }
        let log = log
        screen.onCapture = { log.captured($0) }
        let stream = DisplayStream(request: Self.request, display: Self.display, codec: codec, connection: host,
                                   usesTestPattern: false, source: screen)
        self.stream = stream
        stream.onEncoded { log.encoded(timestamp: $0) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            stream.start(onStarted: { _ in continuation.resume() },
                         onFailure: { continuation.resume(throwing: LatencyHarnessError.streamFailed($0)) })
        }
    }

    /// As often as the host's session, so the bitrate policy sees the round trip and what the link delivers.
    private func startPinging() {
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                if let self, let host {
                    let now = Date().timeIntervalSinceReferenceDate
                    meter.pinged(at: now, sentBytes: host.sentBytes)
                    host.send(.ping(sentAt: now))
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        })
    }

    /// Input on a strict timer, the way a trackpad reports, off the main actor so nothing here delays it.
    private func driveInput(for seconds: Double) async throws {
        guard let client else { return }
        let log = log, scenario = scenario
        // Slightly off the refresh rate, so input lands at every point between two refreshes over a run, as it does by hand.
        let interval = 1 / (scenario.inputsPerSecond * 0.997)
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: DispatchQueue(label: "bench.input", qos: .userInteractive))
        let start = BenchClock.now()
        let state = InputState()
        timer.schedule(deadline: .now(), repeating: interval, leeway: .microseconds(200))
        timer.setEventHandler {
            let elapsed = BenchClock.now() - start
            var startsBurst = false
            if let burst = scenario.burst {
                let phase = elapsed.truncatingRemainder(dividingBy: burst.moving + burst.still)
                guard phase < burst.moving else { state.wasMoving = false; return }
                startsBurst = !state.wasMoving
                state.wasMoving = true
            }
            let id = state.nextID
            state.nextID += 1
            log.sent(id, startsBurst: startsBurst)
            client.send(.input(.pointerMove(display: 1, x: Double(id), y: 0)))
        }
        timer.resume()
        try await Task.sleep(for: .seconds(seconds))
        timer.cancel()
    }

    private func waitFor(_ what: String, seconds: Double, _ condition: () -> Bool) async throws {
        let deadline = BenchClock.now() + seconds
        while !condition() {
            guard BenchClock.now() < deadline else { throw LatencyHarnessError.timedOut(what) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func tearDown() {
        tasks.forEach { $0.cancel() }
        stream?.stop()
        client?.cancel()
        host?.cancel()
        listener?.cancel()
        shaper?.stop()
    }
}

/// Only touched on the input timer's queue.
nonisolated private final class InputState: @unchecked Sendable {
    var nextID = 0
    var wasMoving = false
}

/// Decodes on a queue of its own, as the device's display layer does, and reports each finished frame.
nonisolated final class BenchDecoder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.houwert.mirage.bench.decode", qos: .userInteractive)
    private var session: VTDecompressionSession?
    private var format: CMVideoFormatDescription?
    var onDecoded: (@Sendable (UInt64) -> Void)?

    func decode(_ packet: VideoPacket) {
        queue.async { [self] in
            if packet.isKeyframe, let next = VideoRenderer.format(for: packet) {
                if format.map({ !CMFormatDescriptionEqual($0, otherFormatDescription: next) }) ?? true {
                    if let session { VTDecompressionSessionInvalidate(session) }
                    session = nil
                    VTDecompressionSessionCreate(allocator: nil, formatDescription: next, decoderSpecification: nil,
                                                 imageBufferAttributes: nil, outputCallback: nil, decompressionSessionOut: &session)
                }
                format = next
            }
            guard let session, let format, let sample = VideoRenderer.sampleBuffer(packet.data, format: format) else { return }
            let timestamp = packet.timestamp, onDecoded = onDecoded
            VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { status, _, image, _, _ in
                if status == noErr, image != nil { onDecoded?(timestamp) }
            }
        }
    }
}
#endif
