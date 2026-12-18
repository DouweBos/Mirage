// Domain/Host/FrameSource.swift
// Mirage
//
// Where a stream's frames come from: the screen, or a synthetic pattern for testing without permissions.

#if os(macOS)
import CoreMedia
import CoreVideo
import ScreenCaptureKit

nonisolated struct FrameSourceConfiguration: Equatable, Sendable {
    var width: Int
    var height: Int
    var framesPerSecond: Int
}

nonisolated protocol FrameSource: AnyObject, Sendable {
    /// `frames` runs on the source's queue; `stopped` when capture ends on its own (permission revoked, display gone).
    func start(_ configuration: FrameSourceConfiguration, frames: @escaping @Sendable (CVPixelBuffer, CMTime) -> Void,
               stopped: @escaping @Sendable (String) -> Void) async throws
    func update(_ configuration: FrameSourceConfiguration) async throws
    func stop() async
}

/// Captures one display with ScreenCaptureKit, scaled to the stream's size, cursor included.
nonisolated final class ScreenCaptureSource: NSObject, FrameSource, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let displayID: CGDirectDisplayID
    private let queue = DispatchQueue(label: "dev.houwert.mirage.capture", qos: .userInteractive)
    private var stream: SCStream?
    private var frames: (@Sendable (CVPixelBuffer, CMTime) -> Void)?
    private var stopped: (@Sendable (String) -> Void)?

    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
    }

    func start(_ configuration: FrameSourceConfiguration, frames: @escaping @Sendable (CVPixelBuffer, CMTime) -> Void,
               stopped: @escaping @Sendable (String) -> Void) async throws {
        self.frames = frames
        self.stopped = stopped
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CaptureError.displayNotFound
        }
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []),
                              configuration: Self.configuration(configuration), delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func update(_ configuration: FrameSourceConfiguration) async throws {
        try await stream?.updateConfiguration(Self.configuration(configuration))
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
    }

    private static func configuration(_ configuration: FrameSourceConfiguration) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.width = configuration.width
        config.height = configuration.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(configuration.framesPerSecond))
        config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        config.colorSpaceName = CGColorSpace.sRGB
        config.showsCursor = true
        config.queueDepth = 4
        return config
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid, let pixelBuffer = sampleBuffer.imageBuffer else { return }
        // Idle and blank callbacks carry no new pixels; skipping them is what keeps a still screen cheap.
        let info = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
        if let raw = info?.first?[.status] as? Int, SCFrameStatus(rawValue: raw) != .complete { return }
        frames?(pixelBuffer, sampleBuffer.presentationTimeStamp)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        stopped?(error.localizedDescription)
    }

    enum CaptureError: LocalizedError {
        case displayNotFound
        var errorDescription: String? { "That display isn't available to capture." }
    }
}

/// Moving bars and a sweeping block, encoded like the real screen: `-MirageTestPattern YES`.
nonisolated final class TestPatternSource: FrameSource, @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.houwert.mirage.pattern", qos: .userInteractive)
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private var configuration = FrameSourceConfiguration(width: 2, height: 2, framesPerSecond: 60)
    private var pool: CVPixelBufferPool?
    private var frameIndex = 0

    func start(_ configuration: FrameSourceConfiguration, frames: @escaping @Sendable (CVPixelBuffer, CMTime) -> Void,
               stopped: @escaping @Sendable (String) -> Void) async throws {
        try await update(configuration)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1 / Double(configuration.framesPerSecond))
        timer.setEventHandler { [weak self] in
            guard let self, let buffer = render() else { return }
            frames(buffer, CMClockGetTime(CMClockGetHostTimeClock()))
        }
        timer.resume()
        lock.withLock { self.timer = timer }
    }

    func update(_ configuration: FrameSourceConfiguration) async throws {
        var pool: CVPixelBufferPool?
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: configuration.width,
            kCVPixelBufferHeightKey: configuration.height,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        lock.withLock {
            self.configuration = configuration
            self.pool = pool
            timer?.schedule(deadline: .now(), repeating: 1 / Double(configuration.framesPerSecond))
        }
    }

    func stop() async {
        lock.withLock {
            timer?.cancel()
            timer = nil
        }
    }

    private func render() -> CVPixelBuffer? {
        let index = lock.withLock {
            frameIndex += 1
            return frameIndex
        }
        let (pool, configuration) = lock.withLock { (self.pool, self.configuration) }
        let width = configuration.width, height = configuration.height
        var buffer: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        let bars: [[CGFloat]] = [[0.9, 0.9, 0.9], [0.9, 0.9, 0.1], [0.1, 0.9, 0.9], [0.1, 0.9, 0.1],
                                 [0.9, 0.1, 0.9], [0.9, 0.1, 0.1], [0.1, 0.1, 0.9], [0.15, 0.15, 0.2]]
        let barWidth = CGFloat(width) / CGFloat(bars.count)
        for (offset, color) in bars.enumerated() {
            context.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: 1)
            context.fill(CGRect(x: CGFloat(offset) * barWidth, y: 0, width: barWidth + 1, height: CGFloat(height)))
        }
        // A block sweeping once a second makes dropped frames and latency visible.
        let size = CGFloat(height) / 6
        let travel = CGFloat(width) - size
        let fps = max(1, configuration.framesPerSecond)
        let x = travel * CGFloat(index % fps) / CGFloat(fps)
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: x, y: CGFloat(height) / 2 - size / 2, width: size, height: size))
        return buffer
    }
}
#endif
