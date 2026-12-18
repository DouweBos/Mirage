// Domain/Client/AudioPlayer.swift
// Mirage
//
// Plays the Mac's sound as it arrives, dropping what's late rather than letting it lag behind the picture.

import AVFoundation
import MirageKit

nonisolated final class AudioPlayer: @unchecked Sendable {
    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private var queuedFrames = 0

    func play(_ packet: AudioPacket) {
        lock.lock()
        defer { lock.unlock() }
        guard packet.frameCount > 0 else { return }
        if format?.sampleRate != Double(packet.sampleRate) || format?.channelCount != AVAudioChannelCount(packet.channelCount) {
            guard start(sampleRate: Double(packet.sampleRate), channels: AVAudioChannelCount(packet.channelCount)) else { return }
        }
        guard let format, queuedFrames < Int(format.sampleRate * 0.15),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(packet.frameCount)) else { return }
        buffer.frameLength = AVAudioFrameCount(packet.frameCount)
        let channels = Int(packet.channelCount)
        packet.samples.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for channel in 0..<channels {
                guard let out = buffer.floatChannelData?[channel] else { continue }
                for frame in 0..<packet.frameCount {
                    out[frame] = Float(samples[frame * channels + channel]) / Float(Int16.max)
                }
            }
        }
        queuedFrames += packet.frameCount
        let frames = packet.frameCount
        node.scheduleBuffer(buffer) { [weak self] in
            guard let self else { return }
            lock.withLock { self.queuedFrames -= frames }
        }
    }

    func stop() {
        lock.withLock {
            node.stop()
            engine.stop()
            format = nil
            queuedFrames = 0
        }
    }

    private func start(sampleRate: Double, channels: AVAudioChannelCount) -> Bool {
        node.stop()
        engine.stop()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels) else { return false }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        if engine.attachedNodes.contains(node) == false { engine.attach(node) }
        engine.disconnectNodeOutput(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
        } catch {
            return false
        }
        node.play()
        self.format = format
        queuedFrames = 0
        return true
    }
}
