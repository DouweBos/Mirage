// Domain/Client/AmbientSampler.swift
// Mirage
//
// Turns a stream's keyframes into pictures of the Mac's screen: a tiny blurred one for the glow behind the stream,
// and a snapshot for the host list.

import CoreImage
import CoreMedia
import MirageKit
import VideoToolbox

nonisolated struct AmbientFrame: @unchecked Sendable {
    let glow: CGImage
    let snapshot: CGImage
}

nonisolated final class AmbientSampler: @unchecked Sendable {
    /// Called on the main queue with each new picture.
    var onFrame: (@MainActor (AmbientFrame) -> Void)?
    private let queue = DispatchQueue(label: "mirage.ambient", qos: .utility)
    private let lock = NSLock()
    private var isBusy = false
    private var lastSample = Date.distantPast
    private var session: VTDecompressionSession?
    private var format: CMVideoFormatDescription?
    private let context = CIContext(options: [.cacheIntermediates: false])

    private static let width = 640
    private static let glowWidth = 64
    private static let interval: TimeInterval = 2

    deinit {
        if let session { VTDecompressionSessionInvalidate(session) }
    }

    func sample(_ packet: VideoPacket) {
        let shouldSample = lock.withLock {
            guard !isBusy, Date().timeIntervalSince(lastSample) > Self.interval else { return false }
            isBusy = true
            lastSample = Date()
            return true
        }
        guard shouldSample else { return }
        queue.async { [self] in
            decode(packet)
            lock.withLock { isBusy = false }
        }
    }

    /// Shows a still image as if it had come from the stream; the gallery uses it.
    func show(_ image: CGImage) {
        queue.async { [self] in publish(CIImage(cgImage: image)) }
    }

    private func decode(_ packet: VideoPacket) {
        guard let format = VideoRenderer.format(for: packet),
              let sample = VideoRenderer.sampleBuffer(packet.data, format: format),
              let session = session(for: format, aspect: Double(packet.width) / Double(max(packet.height, 1))) else { return }
        VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { [weak self] status, _, buffer, _, _ in
            guard status == noErr, let buffer else { return }
            self?.publish(CIImage(cvPixelBuffer: buffer))
        }
        VTDecompressionSessionWaitForAsynchronousFrames(session)
    }

    private func session(for format: CMVideoFormatDescription, aspect: Double) -> VTDecompressionSession? {
        if let session, let current = self.format, CMFormatDescriptionEqual(current, otherFormatDescription: format) { return session }
        if let session { VTDecompressionSessionInvalidate(session) }
        // The decoder scales for us, so only a thumbnail is ever produced.
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: Self.width,
            kCVPixelBufferHeightKey: max(1, Int(Double(Self.width) / max(aspect, 0.1)))
        ]
        var created: VTDecompressionSession?
        VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil,
                                     imageBufferAttributes: attributes as CFDictionary, outputCallback: nil,
                                     decompressionSessionOut: &created)
        session = created
        self.format = created == nil ? nil : format
        return created
    }

    private func publish(_ image: CIImage) {
        func scaled(to width: Int) -> CIImage {
            let scale = Double(width) / max(image.extent.width, 1)
            return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        let small = scaled(to: Self.glowWidth)
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: small.extent)
        let large = scaled(to: Self.width)
        guard let glow = context.createCGImage(blurred, from: small.extent),
              let snapshot = context.createCGImage(large, from: large.extent) else { return }
        let frame = AmbientFrame(glow: glow, snapshot: snapshot)
        let callback = onFrame
        DispatchQueue.main.async { callback?(frame) }
    }
}
