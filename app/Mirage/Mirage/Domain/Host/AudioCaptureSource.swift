// Domain/Host/AudioCaptureSource.swift
// Mirage
//
// The Mac's sound output via ScreenCaptureKit, sent as 16-bit PCM: no codec delay, and a LAN has the bandwidth.

#if os(macOS)
import CoreMedia
import MirageKit
import ScreenCaptureKit

nonisolated final class AudioCaptureSource: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let displayID: CGDirectDisplayID
    private let connection: FramedConnection
    private let queue = DispatchQueue(label: "dev.houwert.mirage.audio", qos: .userInteractive)
    private var stream: SCStream?
    private var onError: (@Sendable (String) -> Void)?

    init(displayID: UInt32, connection: FramedConnection) {
        self.displayID = displayID
        self.connection = connection
    }

    func start(onError: @escaping @Sendable (String) -> Void) {
        self.onError = onError
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else { return }
                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = true
                config.sampleRate = 48_000
                config.channelCount = 2
                // Audio needs a display filter; keep its video as small and rare as allowed.
                config.width = 2
                config.height = 2
                config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
                let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
                try await stream.startCapture()
                self.stream = stream
            } catch {
                onError("Couldn't capture the Mac's sound: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        let stream = stream
        self.stream = nil
        Task { try? await stream?.stopCapture() }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let packet = Self.packet(from: sampleBuffer) else { return }
        // Late audio is worse than a gap; skip it while video is backed up.
        guard connection.backlog < 512 * 1024 else { return }
        connection.send(Frame(kind: .audio, payload: packet.encoded()))
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onError?("Sound stopped: \(error.localizedDescription)")
    }

    /// ScreenCaptureKit delivers non-interleaved Float32; the wire carries interleaved Int16.
    static func packet(from sample: CMSampleBuffer) -> AudioPacket? {
        guard let format = sample.formatDescription?.audioStreamBasicDescription else { return nil }
        let channels = Int(format.mChannelsPerFrame)
        let frames = CMSampleBufferGetNumSamples(sample)
        guard channels > 0, frames > 0 else { return nil }
        var block: CMBlockBuffer?
        let listSize = AudioBufferList.sizeInBytes(maximumBuffers: channels)
        let list = AudioBufferList.allocate(maximumBuffers: channels)
        defer { free(list.unsafeMutablePointer) }
        guard CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sample, bufferListSizeNeededOut: nil, bufferListOut: list.unsafeMutablePointer, bufferListSize: listSize,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, blockBufferOut: &block) == noErr else { return nil }
        let isInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        var samples = Data(count: frames * channels * 2)
        samples.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: Int16.self)
            for channel in 0..<channels {
                let buffer = isInterleaved ? list[0] : list[min(channel, list.count - 1)]
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                for frame in 0..<frames {
                    let value = isInterleaved ? data[frame * channels + channel] : data[frame]
                    out[frame * channels + channel] = Int16(max(-1, min(1, value)) * Float(Int16.max))
                }
            }
        }
        let time = UInt64(max(0, sample.presentationTimeStamp.seconds) * 1_000_000)
        return AudioPacket(sampleRate: UInt32(format.mSampleRate), channelCount: UInt8(channels), timestamp: time, samples: samples)
    }
}
#endif
