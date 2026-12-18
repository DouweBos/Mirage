// Domain/Client/AmbientSampler.swift
// Mirage
//
// Turns a stream's keyframes into a tiny, blurred picture of the Mac's screen, for the glow behind the stream.

import CoreImage
import CoreMedia
import MirageKit
import VideoToolbox

nonisolated final class AmbientSampler: @unchecked Sendable {
    /// Called on the main queue with each new picture.
    var onImage: (@MainActor (CGImage) -> Void)?
    private let queue = DispatchQueue(label: "mirage.ambient", qos: .utility)
    private let lock = NSLock()
    private var isBusy = false
    private var lastSample = Date.distantPast
    private var session: VTDecompressionSession?
    private var format: CMVideoFormatDescription?
    private let context = CIContext(options: [.cacheIntermediates: false])

    private static let width = 64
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
        let scale = Double(Self.width) / max(image.extent.width, 1)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: small.extent)
        guard let picture = context.createCGImage(blurred, from: small.extent) else { return }
        let callback = onImage
        DispatchQueue.main.async { callback?(picture) }
    }
}
