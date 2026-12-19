// Domain/Host/DisplayStream.swift
// Mirage
//
// One display streamed on one channel: capture, encode, send, and adapt to the network every couple of seconds.

#if os(macOS)
import CoreMedia
import MirageKit

final class DisplayStream {
    let displayID: UInt32
    private let request: StreamRequest
    private let display: DisplayInfo
    private let pipeline: StreamPipeline
    private let source: any FrameSource
    private var settings: StreamSettings
    private let policy: BitratePolicy
    private var samples: [Double] = []
    /// The lowest round trip seen lately, creeping up slowly so a new route is learned.
    private var baseline: Double?
    private var delivered: Double?
    private var lastResize: ContinuousClock.Instant?
    private var atFloorSince: ContinuousClock.Instant?
    private static let resizeEvery: Duration = .seconds(3)
    private static let resizeAfter: Duration = .seconds(5)
    private var isStopped = false

    /// `source` replaces the screen, for the latency benchmark's synthetic one.
    init(request: StreamRequest, display: DisplayInfo, codec: VideoPacket.Codec, connection: FramedConnection, usesTestPattern: Bool,
         source: (any FrameSource)? = nil) {
        self.request = request
        self.display = display
        displayID = display.id
        let framesPerSecond = request.isThumbnail ? 15 : min(request.maxFramesPerSecond, max(display.refreshRate, 60), 120)
        settings = StreamSettings(codec: codec == .hevc ? .hevc : .h264, framesPerSecond: framesPerSecond)
        policy = BitratePolicy(targetFramesPerSecond: framesPerSecond)
        self.source = source ?? (usesTestPattern ? TestPatternSource() : ScreenCaptureSource(displayID: display.id))
        pipeline = StreamPipeline(channel: request.channel, codec: codec, connection: connection, refinesStills: !request.isThumbnail)
        settings.bitrate = initialBitrate
    }

    /// Roughly 0.1 bit per pixel per frame, enough for crisp text on HEVC; thumbnails stay small.
    private var initialBitrate: Int {
        let size = frameSize
        if request.isThumbnail { return 1_500_000 }
        let estimate = Double(size.width * size.height * settings.framesPerSecond) * (settings.codec == .hevc ? 0.08 : 0.12)
        return min(policy.maximumBitrate, max(policy.minimumBitrate, Int(estimate)))
    }

    private var frameSize: (width: Int, height: Int) {
        StreamGeometry.fit(width: display.pixelWidth, height: display.pixelHeight, maxWidth: request.maxPixelWidth,
                           maxHeight: request.maxPixelHeight, scale: settings.resolutionScale)
    }

    private var configuration: FrameSourceConfiguration {
        let size = frameSize
        return FrameSourceConfiguration(width: size.width, height: size.height, framesPerSecond: settings.framesPerSecond)
    }

    func start(onStarted: @escaping (StreamDescription) -> Void, onFailure: @escaping (String) -> Void) {
        let configuration = configuration
        let pipeline = pipeline
        Task {
            do {
                try pipeline.configure(configuration, bitrate: settings.bitrate)
                try await source.start(configuration, frames: { pipeline.push($0, time: $1) }, stopped: { message in
                    Task { @MainActor in onFailure(message) }
                })
                guard !isStopped else { await source.stop(); return }
                onStarted(StreamDescription(channel: request.channel, displayID: displayID, pixelWidth: configuration.width,
                                            pixelHeight: configuration.height, framesPerSecond: configuration.framesPerSecond))
            } catch {
                onFailure(Self.describe(error))
            }
        }
    }

    func stop() {
        isStopped = true
        pipeline.invalidate()
        let source = source
        Task { await source.stop() }
    }

    func requestKeyframe() {
        pipeline.requestKeyframe()
    }

    /// Each encoded frame's timestamp as it leaves the encoder, for the latency benchmark.
    func onEncoded(_ handler: @escaping @Sendable (UInt64) -> Void) {
        pipeline.onEncoded = handler
    }

    /// Called once per pong; every second one feeds the bitrate policy.
    func adapt(_ measurement: LinkMeter.Sample) {
        guard !request.isThumbnail, !isStopped else { return }
        samples.append(measurement.roundTripMilliseconds)
        if let delivered = measurement.deliveredBitsPerSecond { self.delivered = delivered }
        guard samples.count >= 2 else { return }
        // The better of two pings: one slow answer is Wi-Fi jitter, two are a queue.
        let roundTrip = samples.min() ?? 0
        samples = []
        let floor = min(baseline.map { $0 + 0.5 } ?? roundTrip, roundTrip)
        baseline = floor
        let share = pipeline.takeShare()
        let sample = NetworkSample(roundTripMilliseconds: roundTrip, lossRate: pipeline.takeDropRate(), baselineRoundTripMilliseconds: floor,
                                   deliveredBitsPerSecond: delivered.map { $0 * share })
        var next = policy.adjust(settings, for: sample)
        let resized = next.resolutionScale != settings.resolutionScale || next.framesPerSecond != settings.framesPerSecond
        if settings.bitrate > policy.minimumBitrate { atFloorSince = nil } else if atFloorSince == nil { atFloorSince = .now }
        // The bitrate moves every sample. A resize restarts capture and sends a keyframe through the narrow link, which
        // costs more than it saves through a short drop, so it waits for a link that stays bad, and for the last resize.
        let isLasting = atFloorSince.map { ContinuousClock.now - $0 >= Self.resizeAfter } ?? false
        let isRecent = lastResize.map { ContinuousClock.now - $0 < Self.resizeEvery } ?? false
        if resized, isRecent || (next.resolutionScale < settings.resolutionScale || next.framesPerSecond < settings.framesPerSecond) && !isLasting {
            next = settings
        }
        guard next != settings else { return }
        if resized { lastResize = .now }
        settings = next
        let configuration = configuration
        let pipeline = pipeline
        let source = source
        Task {
            if resized {
                try? pipeline.configure(configuration, bitrate: next.bitrate)
                try? await source.update(configuration)
            } else {
                pipeline.update(bitrate: next.bitrate, framesPerSecond: next.framesPerSecond)
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        if (error as NSError).domain == "com.apple.ScreenCaptureKit.SCStreamErrorDomain" {
            return "Mirage Host can't record the screen. Allow Screen Recording for it in System Settings on the Mac."
        }
        return error.localizedDescription
    }
}

/// The hot path, off the main actor: frames in from capture, packets out to the connection.
nonisolated final class StreamPipeline: @unchecked Sendable {
    private let channel: UInt8
    private let codec: VideoPacket.Codec
    private let connection: FramedConnection
    private let lock = NSLock()
    private var encoder: VideoEncoder?
    private var bitrate = 0
    private var sequence: UInt32 = 0
    private var wantsKeyframe = true
    private var lastFrame: (CVPixelBuffer, CMTime)?
    private var framesSeen = 0
    private var framesDropped = 0
    private var ownSent = 0
    private var sentMark = (own: 0, all: 0)
    private let refinesStills: Bool
    private let stillTimer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "dev.houwert.mirage.still", qos: .utility))
    private let warmTimer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "dev.houwert.mirage.warm", qos: .userInteractive))
    private var isRefined = true
    /// When the screen last changed; repeats stop a while after it.
    private var changedAt = DispatchTime.now()
    /// The latest frame was skipped for a full send queue and still has to go out.
    private var isBehind = false
    var onEncoded: (@Sendable (UInt64) -> Void)?

    init(channel: UInt8, codec: VideoPacket.Codec, connection: FramedConnection, refinesStills: Bool) {
        self.channel = channel
        self.codec = codec
        self.connection = connection
        self.refinesStills = refinesStills
        stillTimer.setEventHandler { [weak self] in self?.timerFired() }
        stillTimer.schedule(deadline: .distantFuture)
        stillTimer.resume()
        warmTimer.setEventHandler { [weak self] in self?.keepWarm() }
        warmTimer.schedule(deadline: .distantFuture)
        warmTimer.resume()
    }

    deinit {
        stillTimer.cancel()
        warmTimer.cancel()
    }

    /// An idle encoder slows down: the first frame after a gap takes ~16 ms instead of ~9. Repeating the last frame this
    /// often keeps it quick, for a few hundred bytes each: unchanged blocks are copied, so a sharpened still stays sharp.
    private static let warmEvery: DispatchTimeInterval = .milliseconds(50)
    /// Long enough to cover reading a line before reaching for the mouse; past it an idle screen costs nothing.
    private static let warmFor: UInt64 = 5_000_000_000

    private func keepWarm() {
        lock.lock()
        guard DispatchTime.now().uptimeNanoseconds - changedAt.uptimeNanoseconds < Self.warmFor else {
            warmTimer.schedule(deadline: .distantFuture)
            lock.unlock()
            return
        }
        guard !isBehind, let encoder, let (buffer, time) = lastFrame, connection.backlog < maxBacklog / 4 else {
            lock.unlock()
            return
        }
        let warmTime = CMTimeAdd(time, CMTime(value: 1, timescale: 1000))
        lastFrame = (buffer, warmTime)
        lock.unlock()
        encoder.encode(buffer, time: warmTime, forceKeyframe: false)
    }

    /// Quiet for this long counts as still. Shorter pauses happen mid-gesture, where a big sharp frame would hold up the next ones.
    private static let stillAfter: DispatchTimeInterval = .seconds(1)
    /// How soon a skipped frame is tried again.
    private static let catchUpAfter: DispatchTimeInterval = .milliseconds(50)

    /// About an eighth of a second of video: past it a frame waits behind the queue instead of joining it.
    private var maxBacklog: Int { max(48 * 1024, bitrate / 8 / 8) }
    /// Below this the link is the limit; a sharp still would hold up the next frames for longer than it's worth.
    private static let refinesAbove = 8_000_000

    private func timerFired() {
        lock.lock()
        guard isBehind else { lock.unlock(); return refineStill() }
        guard let encoder, let (buffer, time) = lastFrame else { lock.unlock(); return }
        if connection.backlog > maxBacklog {
            stillTimer.schedule(deadline: .now() + Self.catchUpAfter)
            lock.unlock()
            return
        }
        // A still screen sends nothing more, so the skipped frame is the picture the client would otherwise miss.
        isBehind = false
        let forceKeyframe = wantsKeyframe
        wantsKeyframe = false
        let catchUpTime = CMTimeAdd(time, CMTime(value: 1, timescale: 1000))
        lastFrame = (buffer, catchUpTime)
        if refinesStills { stillTimer.schedule(deadline: .now() + Self.stillAfter) }
        lock.unlock()
        encoder.encode(buffer, time: catchUpTime, forceKeyframe: forceKeyframe)
    }

    private func refineStill() {
        lock.lock()
        guard !isRefined, bitrate >= Self.refinesAbove, let encoder, let (buffer, time) = lastFrame else { lock.unlock(); return }
        isRefined = true
        let stillTime = CMTimeAdd(time, CMTime(value: 1, timescale: 1000))
        lastFrame = (buffer, stillTime)
        lock.unlock()
        encoder.refine(buffer, time: stillTime)
    }

    /// A new size needs a new encoder; the first frame after it is a keyframe.
    func configure(_ configuration: FrameSourceConfiguration, bitrate: Int) throws {
        let current = lock.withLock { encoder }
        if let current, current.width == configuration.width, current.height == configuration.height {
            update(bitrate: bitrate, framesPerSecond: configuration.framesPerSecond)
            return
        }
        let channel = channel, codec = codec, connection = connection
        let (width, height) = (configuration.width, configuration.height)
        let encoder = try VideoEncoder(codec: codec, width: width, height: height, framesPerSecond: configuration.framesPerSecond,
                                       bitrate: bitrate) { [weak self] output in
            guard let self else { return }
            let packet = VideoPacket(channel: channel, codec: codec, isKeyframe: output.isKeyframe, sequence: nextSequence(),
                                     timestamp: UInt64(max(0, output.timestamp.seconds) * 1_000_000), width: UInt16(width),
                                     height: UInt16(height), parameterSets: output.parameterSets, data: output.data)
            onEncoded?(packet.timestamp)
            let payload = packet.encoded()
            lock.withLock { self.ownSent += payload.count }
            connection.send(Frame(kind: .video, payload: payload))
        }
        lock.withLock {
            self.encoder = encoder
            self.bitrate = bitrate
            wantsKeyframe = true
            lastFrame = nil
        }
    }

    func update(bitrate: Int, framesPerSecond: Int) {
        let encoder = lock.withLock {
            self.bitrate = bitrate
            return self.encoder
        }
        encoder?.update(framesPerSecond: framesPerSecond, bitrate: bitrate)
    }

    func push(_ pixelBuffer: CVPixelBuffer, time: CMTime) {
        lock.lock()
        guard let encoder else { lock.unlock(); return }
        framesSeen += 1
        // Skip frames before encoding, never after: dropping encoded frames would break the frames that reference them.
        // Frames from a resized capture arrive briefly after reconfiguring; the encoder can't take them.
        guard CVPixelBufferGetWidth(pixelBuffer) == encoder.width, CVPixelBufferGetHeight(pixelBuffer) == encoder.height else {
            lock.unlock()
            return
        }
        if connection.backlog > maxBacklog {
            framesDropped += 1
            lastFrame = (pixelBuffer, time)
            isBehind = true
            isRefined = !refinesStills
            stillTimer.schedule(deadline: .now() + Self.catchUpAfter)
            lock.unlock()
            return
        }
        isBehind = false
        let forceKeyframe = wantsKeyframe
        wantsKeyframe = false
        lastFrame = (pixelBuffer, time)
        isRefined = !refinesStills
        if refinesStills {
            changedAt = .now()
            stillTimer.schedule(deadline: .now() + Self.stillAfter)
            warmTimer.schedule(deadline: .now() + Self.warmEvery, repeating: Self.warmEvery)
        }
        lock.unlock()
        encoder.encode(pixelBuffer, time: time, forceKeyframe: forceKeyframe)
    }

    /// A still screen sends no frames, so a keyframe request re-encodes the last one.
    func requestKeyframe() {
        lock.lock()
        guard let encoder, let (buffer, time) = lastFrame else {
            wantsKeyframe = true
            lock.unlock()
            return
        }
        let keyTime = CMTimeAdd(time, CMTime(value: 1, timescale: 1000))
        lastFrame = (buffer, keyTime)
        isBehind = false
        // A keyframe at the motion rate is soft again; sharpen it once more.
        isRefined = !refinesStills
        if refinesStills { stillTimer.schedule(deadline: .now() + Self.stillAfter) }
        lock.unlock()
        encoder.encode(buffer, time: keyTime, forceKeyframe: true)
    }

    /// This stream's part of what the connection sent since last asked; other displays share the link.
    func takeShare() -> Double {
        lock.withLock {
            let all = connection.sentBytes
            defer { sentMark = (ownSent, all) }
            let total = all - sentMark.all
            return total > 0 ? min(1, Double(ownSent - sentMark.own) / Double(total)) : 1
        }
    }

    func takeDropRate() -> Double {
        lock.withLock {
            defer { framesSeen = 0; framesDropped = 0 }
            return framesSeen == 0 ? 0 : Double(framesDropped) / Double(framesSeen)
        }
    }

    func invalidate() {
        lock.withLock {
            encoder = nil
            lastFrame = nil
        }
    }

    private func nextSequence() -> UInt32 {
        lock.withLock {
            defer { sequence &+= 1 }
            return sequence
        }
    }
}
#endif
