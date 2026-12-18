// Domain/Client/VideoRouter.swift
// Mirage

import CoreGraphics
import Foundation
import MirageKit

/// Sends each channel's packets to the renderer showing it, and its keyframes to ambient samplers.
/// Packets for channels nobody shows are dropped.
nonisolated final class VideoRouter: @unchecked Sendable {
    private let lock = NSLock()
    private struct WeakRenderer { weak var renderer: VideoRenderer? }
    private struct WeakSampler { weak var sampler: AmbientSampler? }
    /// Weak, so a view that went away without detaching doesn't keep its layer alive.
    private var renderers: [UInt8: WeakRenderer] = [:]
    private var samplers: [UInt8: [WeakSampler]] = [:]
    private var keyframeRequester: (@Sendable (UInt8) -> Void)?

    func setKeyframeRequester(_ requester: (@Sendable (UInt8) -> Void)?) {
        lock.withLock { keyframeRequester = requester }
    }

    func attach(_ renderer: VideoRenderer, to channel: UInt8) {
        let requester = lock.withLock {
            renderers = renderers.filter { $0.value.renderer != nil && $0.value.renderer !== renderer }
            renderers[channel] = WeakRenderer(renderer: renderer)
            return keyframeRequester
        }
        renderer.reset()
        renderer.requestKeyframe = { [weak self] in self?.requestKeyframe(channel) }
        // A view that appears mid-stream needs a keyframe to start from.
        requester?(channel)
    }

    func detach(_ renderer: VideoRenderer) {
        lock.withLock { renderers = renderers.filter { $0.value.renderer !== renderer } }
    }

    /// Samplers only see keyframes, so they cost one small decode every few seconds at most.
    func attach(_ sampler: AmbientSampler, to channel: UInt8) {
        lock.withLock {
            removeSampler(sampler)
            samplers[channel, default: []].append(WeakSampler(sampler: sampler))
        }
    }

    func detach(_ sampler: AmbientSampler) {
        lock.withLock { removeSampler(sampler) }
    }

    func deliver(_ packet: VideoPacket) {
        let (renderer, taps) = lock.withLock {
            (renderers[packet.channel]?.renderer, packet.isKeyframe ? samplers[packet.channel]?.compactMap(\.sampler) ?? [] : [])
        }
        renderer?.enqueue(packet)
        taps.forEach { $0.sample(packet) }
    }

    #if DEBUG
    @MainActor func showStill(_ image: CGImage, on channel: UInt8) {
        let (renderer, taps) = lock.withLock { (renderers[channel]?.renderer, samplers[channel]?.compactMap(\.sampler) ?? []) }
        renderer?.showStill(image)
        taps.forEach { $0.show(image) }
    }
    #endif

    private func removeSampler(_ sampler: AmbientSampler) {
        samplers = samplers.compactMapValues { list in
            let kept = list.filter { $0.sampler != nil && $0.sampler !== sampler }
            return kept.isEmpty ? nil : kept
        }
    }

    private func requestKeyframe(_ channel: UInt8) {
        let requester = lock.withLock { keyframeRequester }
        requester?(channel)
    }
}
