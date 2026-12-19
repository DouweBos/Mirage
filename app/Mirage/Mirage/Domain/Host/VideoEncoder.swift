// Domain/Host/VideoEncoder.swift
// Mirage
//
// Hardware HEVC or H.264 tuned for latency: no frame reordering, low-latency rate control, keyframes on demand.

#if os(macOS)
import CoreMedia
import MirageKit
import VideoToolbox

nonisolated final class VideoEncoder: @unchecked Sendable {
    struct Output {
        var isKeyframe: Bool
        var parameterSets: [Data]
        var data: Data
        var timestamp: CMTime
    }

    let codec: VideoPacket.Codec
    let width: Int
    let height: Int
    private let session: VTCompressionSession
    private let output: (Output) -> Void
    private let lock = NSLock()
    private var rate = (framesPerSecond: 60, bitrate: 0)

    init(codec: VideoPacket.Codec, width: Int, height: Int, framesPerSecond: Int, bitrate: Int,
         output: @escaping (Output) -> Void) throws {
        self.codec = codec
        self.width = width
        self.height = height
        self.output = output
        session = try Self.makeSession(codec: codec, width: width, height: height)
        let profile = codec == .hevc ? kVTProfileLevel_HEVC_Main_AutoLevel : kVTProfileLevel_H264_High_AutoLevel
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: profile)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaximizePowerEfficiency, value: kCFBooleanFalse)
        // Keyframes come on request (new viewer, decode error); a periodic one heals anything missed.
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 30 as CFNumber)
        update(framesPerSecond: framesPerSecond, bitrate: bitrate)
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    deinit {
        VTCompressionSessionInvalidate(session)
    }

    private static let supported: [VideoPacket.Codec: Bool] = [.hevc: canCreate(.hevc), .h264: canCreate(.h264)]

    static func supports(_ codec: VideoPacket.Codec) -> Bool {
        supported[codec] ?? false
    }

    private static func canCreate(_ codec: VideoPacket.Codec) -> Bool {
        guard let session = try? makeSession(codec: codec, width: 640, height: 360) else { return false }
        VTCompressionSessionInvalidate(session)
        return true
    }

    private static func makeSession(codec: VideoPacket.Codec, width: Int, height: Int) throws -> VTCompressionSession {
        let type = codec == .hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264
        var lowLatency: [CFString: Any] = [
            kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true,
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true
        ]
        var session: VTCompressionSession?
        var status = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: type,
                                                encoderSpecification: lowLatency as CFDictionary, imageBufferAttributes: nil,
                                                compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
                                                compressionSessionOut: &session)
        if status != noErr {
            // Not every encoder offers low-latency rate control; fall back to the plain hardware one.
            lowLatency[kVTVideoEncoderSpecification_EnableLowLatencyRateControl] = nil
            status = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: type,
                                                encoderSpecification: lowLatency as CFDictionary, imageBufferAttributes: nil,
                                                compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
                                                compressionSessionOut: &session)
        }
        guard status == noErr, let session else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return session
    }

    func update(framesPerSecond: Int, bitrate: Int) {
        lock.withLock { rate = (framesPerSecond, bitrate) }
        applyRate(bitrate: bitrate, burst: 0.25 * 1.5)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: framesPerSecond as CFNumber)
    }

    private func applyRate(bitrate: Int, burst: Double) {
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
        // Caps bursts (a keyframe after a static screen) at a quarter second of the average.
        let limits = [Double(bitrate) / 8 * burst, 0.25] as CFArray
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_DataRateLimits, value: limits)
    }

    /// Re-encodes a still frame close to lossless, so text the rate control left soft sharpens once the screen stops.
    /// The rate is lifted for this one frame only; lifting just the QP cap makes the encoder drop the next frames to repay it.
    func refine(_ pixelBuffer: CVPixelBuffer, time: CMTime) {
        let rate = lock.withLock { rate }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxAllowedFrameQP, value: (codec == .hevc ? 20 : 22) as CFNumber)
        applyRate(bitrate: rate.bitrate * 20, burst: 5)
        encode(pixelBuffer, time: time, forceKeyframe: false)
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: time)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxAllowedFrameQP, value: 51 as CFNumber)
        applyRate(bitrate: rate.bitrate, burst: 0.25 * 1.5)
    }

    func encode(_ pixelBuffer: CVPixelBuffer, time: CMTime, forceKeyframe: Bool) {
        let properties = forceKeyframe ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        VTCompressionSessionEncodeFrame(session, imageBuffer: pixelBuffer, presentationTimeStamp: time, duration: .invalid,
                                        frameProperties: properties, infoFlagsOut: nil) { [weak self] status, _, sample in
            guard status == noErr, let sample, let self else { return }
            handle(sample)
        }
    }

    private func handle(_ sample: CMSampleBuffer) {
        guard let block = sample.dataBuffer else { return }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let isKeyframe = !(attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)
        var data = Data(count: CMBlockBufferGetDataLength(block))
        data.withUnsafeMutableBytes { buffer in
            _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: buffer.count, destination: buffer.baseAddress!)
        }
        let parameterSets = isKeyframe ? sample.formatDescription.map(Self.parameterSets) ?? [] : []
        output(Output(isKeyframe: isKeyframe, parameterSets: parameterSets, data: data, timestamp: sample.presentationTimeStamp))
    }

    private static func parameterSets(of format: CMFormatDescription) -> [Data] {
        let isHEVC = CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_HEVC
        var count = 0
        var sets: [Data] = []
        var index = 0
        repeat {
            var pointer: UnsafePointer<UInt8>?
            var size = 0
            let status = isHEVC
                ? CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &pointer,
                                                                     parameterSetSizeOut: &size, parameterSetCountOut: &count,
                                                                     nalUnitHeaderLengthOut: nil)
                : CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &pointer,
                                                                     parameterSetSizeOut: &size, parameterSetCountOut: &count,
                                                                     nalUnitHeaderLengthOut: nil)
            guard status == noErr, let pointer else { break }
            sets.append(Data(bytes: pointer, count: size))
            index += 1
        } while index < count
        return sets
    }
}
#endif
