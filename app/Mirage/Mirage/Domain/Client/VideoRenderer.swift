// Domain/Client/VideoRenderer.swift
// Mirage
//
// Hands encoded frames straight to an AVSampleBufferDisplayLayer, which decodes in hardware and shows each frame
// as soon as it's ready: no jitter buffer, since latency matters more than smoothness here.

import AVFoundation
import CoreMedia
import MirageKit

nonisolated final class VideoRenderer: @unchecked Sendable {
    /// Created on the main actor with its view; its renderer accepts frames from any queue.
    nonisolated(unsafe) let layer: AVSampleBufferDisplayLayer
    nonisolated(unsafe) private let output: AVSampleBufferVideoRenderer
    private let lock = NSLock()
    private var format: CMVideoFormatDescription?
    private var lastSequence: UInt32?
    private var awaitsKeyframe = true
    private var size = CGSize.zero
    /// Set by the router: asks the host for a fresh keyframe after a gap or decode error.
    var requestKeyframe: (@Sendable () -> Void)?
    /// Called on the main queue when the picture's size changes, including the first frame.
    var onSizeChange: (@MainActor (CGSize) -> Void)?

    @MainActor init() {
        layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = .resizeAspect
        output = layer.sampleBufferRenderer
    }

    func enqueue(_ packet: VideoPacket) {
        lock.lock()
        defer { lock.unlock() }
        if packet.isKeyframe {
            guard let format = Self.format(for: packet) else { return }
            self.format = format
            awaitsKeyframe = false
        } else if awaitsKeyframe {
            return
        } else if let last = lastSequence, packet.sequence != last &+ 1 {
            awaitsKeyframe = true
            requestKeyframe?()
            return
        }
        lastSequence = packet.sequence
        let renderer = output
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
            renderer.flush()
            if !packet.isKeyframe {
                awaitsKeyframe = true
                requestKeyframe?()
                return
            }
        }
        guard let format, let sample = Self.sampleBuffer(packet.data, format: format) else { return }
        renderer.enqueue(sample)
        let newSize = CGSize(width: Int(packet.width), height: Int(packet.height))
        if newSize != size {
            size = newSize
            let callback = onSizeChange
            DispatchQueue.main.async { callback?(newSize) }
        }
    }

    /// Clears the picture, e.g. before switching to another display.
    func reset() {
        lock.withLock {
            awaitsKeyframe = true
            lastSequence = nil
            size = .zero
            output.flush(removingDisplayedImage: true, completionHandler: nil)
        }
    }

    #if DEBUG
    /// The gallery shows a still of a Mac desktop where video would be, so screens render without a Mac.
    @MainActor func showStill(_ image: CGImage) {
        let still = layer.sublayers?.first { $0.name == "still" } ?? {
            let still = CALayer()
            still.name = "still"
            still.contentsGravity = .resizeAspect
            layer.addSublayer(still)
            return still
        }()
        still.contents = image
        still.frame = layer.bounds
        let newSize = CGSize(width: image.width, height: image.height)
        lock.withLock { size = newSize }
        onSizeChange?(newSize)
    }
    #endif

    static func format(for packet: VideoPacket) -> CMVideoFormatDescription? {
        guard !packet.parameterSets.isEmpty else { return nil }
        let pointers = packet.parameterSets.map { set -> UnsafeMutablePointer<UInt8> in
            let pointer = UnsafeMutablePointer<UInt8>.allocate(capacity: set.count)
            set.copyBytes(to: pointer, count: set.count)
            return pointer
        }
        defer { pointers.forEach { $0.deallocate() } }
        let sizes = packet.parameterSets.map(\.count)
        var format: CMVideoFormatDescription?
        let status = pointers.map { UnsafePointer($0) }.withUnsafeBufferPointer { pointerBuffer in
            sizes.withUnsafeBufferPointer { sizeBuffer in
                switch packet.codec {
                case .hevc:
                    CMVideoFormatDescriptionCreateFromHEVCParameterSets(
                        allocator: nil, parameterSetCount: pointers.count, parameterSetPointers: pointerBuffer.baseAddress!,
                        parameterSetSizes: sizeBuffer.baseAddress!, nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &format)
                case .h264:
                    CMVideoFormatDescriptionCreateFromH264ParameterSets(
                        allocator: nil, parameterSetCount: pointers.count, parameterSetPointers: pointerBuffer.baseAddress!,
                        parameterSetSizes: sizeBuffer.baseAddress!, nalUnitHeaderLength: 4, formatDescriptionOut: &format)
                }
            }
        }
        return status == noErr ? format : nil
    }

    static func sampleBuffer(_ data: Data, format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: data.count,
                                                 flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block else { return nil }
        let copied = data.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0,
                                                                          dataLength: data.count) }
        guard copied == noErr else { return nil }
        var sample: CMSampleBuffer?
        var size = data.count
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1,
                                        sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
                                        sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}
