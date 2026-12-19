// BenchScreen.swift
// MirageTests
//
// A synthetic Mac screen for the latency benchmark: a text-heavy desktop that changes only when input arrives,
// delivered at the display's refresh like ScreenCaptureKit, so a still screen sends nothing.

#if os(macOS)
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
@testable import Mirage

nonisolated final class BenchScreen: FrameSource, @unchecked Sendable {
    enum Change: String, Codable, Sendable {
        /// The pointer moves a few pixels.
        case move
        /// The whole page scrolls a line.
        case scroll
        /// One glyph appears.
        case type
    }

    struct Capture {
        let timestamp: UInt64
        let latestInput: Int
        let capturedAt: Double
    }

    private let queue = DispatchQueue(label: "dev.houwert.mirage.bench.screen", qos: .userInteractive)
    private let lock = NSLock()
    private let refreshRate: Int
    private var timer: DispatchSourceTimer?
    private var configuration = FrameSourceConfiguration(width: 2, height: 2, framesPerSecond: 60)
    private var pool: CVPixelBufferPool?
    private var page: [UInt8] = []
    private var pageHeight = 0
    private var pointer = (x: 200, y: 300, step: 6)
    private var scroll = 0
    private var typed = 0
    private var isDirty = true
    private var latestInput = -1
    private var frames: (@Sendable (CVPixelBuffer, CMTime) -> Void)?
    /// Every frame handed to the encoder, for matching decoded frames back to the input they show.
    var onCapture: (@Sendable (Capture) -> Void)?

    init(refreshRate: Int = 120) {
        self.refreshRate = refreshRate
    }

    func apply(_ change: Change, input: Int) {
        lock.withLock {
            switch change {
            case .move:
                pointer.x += pointer.step
                if pointer.x > configuration.width - 60 || pointer.x < 20 { pointer.step = -pointer.step }
            case .scroll: scroll += 14
            case .type: typed += 1
            }
            latestInput = max(latestInput, input)
            isDirty = true
        }
    }

    func start(_ configuration: FrameSourceConfiguration, frames: @escaping @Sendable (CVPixelBuffer, CMTime) -> Void,
               stopped: @escaping @Sendable (String) -> Void) async throws {
        try await update(configuration)
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: .now(), repeating: 1 / Double(refreshRate), leeway: .microseconds(200))
        timer.setEventHandler { [weak self] in self?.vsync() }
        lock.withLock {
            self.frames = frames
            self.timer = timer
        }
        timer.resume()
    }

    func update(_ configuration: FrameSourceConfiguration) async throws {
        var pool: CVPixelBufferPool?
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferWidthKey: configuration.width,
            kCVPixelBufferHeightKey: configuration.height,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        let (page, pageHeight) = Self.makePage(width: configuration.width, height: configuration.height)
        lock.withLock {
            self.configuration = configuration
            self.pool = pool
            self.page = page
            self.pageHeight = pageHeight
            isDirty = true
        }
    }

    func stop() async {
        lock.withLock {
            timer?.cancel()
            timer = nil
        }
    }

    /// Like ScreenCaptureKit: one frame per refresh, and only when something changed.
    private func vsync() {
        lock.lock()
        guard isDirty, let frames, let pool else { lock.unlock(); return }
        isDirty = false
        let input = latestInput
        let scene = Scene(pointer: (pointer.x, pointer.y), scroll: scroll, typed: typed)
        let (width, height) = (configuration.width, configuration.height)
        lock.unlock()
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else { return }
        render(scene, into: buffer, size: (width, height))
        let time = CMClockGetTime(CMClockGetHostTimeClock())
        onCapture?(Capture(timestamp: UInt64(max(0, time.seconds) * 1_000_000), latestInput: input, capturedAt: BenchClock.now()))
        frames(buffer, time)
    }

    private func render(_ scene: Scene, into buffer: CVPixelBuffer, size: (width: Int, height: Int)) {
        let (width, height) = size
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)?.assumingMemoryBound(to: UInt8.self),
              let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return }
        let lumaStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        page.withUnsafeBufferPointer { page in
            for row in 0..<height {
                let source = ((row + scene.scroll) % pageHeight) * width
                (luma + row * lumaStride).update(from: page.baseAddress! + source, count: width)
            }
        }
        memset(chroma, 128, CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) * CVPixelBufferGetHeightOfPlane(buffer, 1))
        // Typed glyphs fill a line near the top, wrapping when it's full.
        let plane = Plane(base: luma, stride: lumaStride, width: width, height: height)
        let perLine = max(1, (width - 400) / 10)
        for index in 0..<(scene.typed % (perLine * 4)) {
            plane.fill(CGRect(x: 200 + (index % perLine) * 10, y: 120 + (index / perLine) * 22, width: 7, height: 12), value: 30)
        }
        plane.fill(CGRect(x: scene.pointer.x - 2, y: scene.pointer.y - 2, width: 28, height: 40), value: 235)
        plane.fill(CGRect(x: scene.pointer.x, y: scene.pointer.y, width: 24, height: 36), value: 16)
    }

    /// A plane of luma: where it is, its row length and its size.
    private struct Plane {
        let base: UnsafeMutablePointer<UInt8>
        let stride: Int
        let width: Int
        let height: Int

        func fill(_ rect: CGRect, value: UInt8) {
            let rect = (x: Int(rect.minX), y: Int(rect.minY), width: Int(rect.width), height: Int(rect.height))
            let left = max(0, rect.x), right = min(width, rect.x + rect.width)
            let top = max(0, rect.y), bottom = min(height, rect.y + rect.height)
            guard left < right, top < bottom else { return }
            for row in top..<bottom {
                memset(base + row * stride + left, Int32(value), right - left)
            }
        }
    }

    private struct Scene {
        var pointer: (x: Int, y: Int)
        var scroll: Int
        var typed: Int
    }

    /// Windows of text lines on a desktop, twice the screen's height so scrolling has somewhere to go.
    private static func makePage(width: Int, height: Int) -> ([UInt8], Int) {
        let pageHeight = height * 2
        var page = [UInt8](repeating: 92, count: width * pageHeight)
        var random = SplitMix(seed: 0x4D49_5241)
        page.withUnsafeMutableBufferPointer { page in
            let plane = Plane(base: page.baseAddress!, stride: width, width: width, height: pageHeight)
            var top = 40
            while top < pageHeight - 200 {
                let left = 60 + Int(random.next() % 200)
                let windowWidth = width - left - 60 - Int(random.next() % 300)
                let windowHeight = 300 + Int(random.next() % 500)
                plane.fill(CGRect(x: left, y: top, width: windowWidth, height: windowHeight), value: 236)
                plane.fill(CGRect(x: left, y: top, width: windowWidth, height: 28), value: 200)
                var line = top + 44
                while line < top + windowHeight - 20 {
                    var x = left + 24 + Int(random.next() % 3) * 40
                    let end = left + 24 + Int(random.next() % UInt64(max(1, windowWidth - 48)))
                    while x < end {
                        let word = 2 + Int(random.next() % 9)
                        for _ in 0..<word where x < end {
                            plane.fill(CGRect(x: x, y: line, width: 6, height: 11), value: UInt8(20 + random.next() % 60))
                            x += 8
                        }
                        x += 8
                    }
                    line += 20
                }
                top += windowHeight + 30
            }
        }
        return (page, pageHeight)
    }
}

/// A fixed sequence, so every run draws the same desktop.
nonisolated struct SplitMix {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

nonisolated enum BenchClock {
    /// Seconds on the monotonic clock every part of the benchmark shares.
    static func now() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}
#endif
