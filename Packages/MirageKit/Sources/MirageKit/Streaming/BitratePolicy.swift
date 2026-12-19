// Streaming/BitratePolicy.swift
// MirageKit
//
// Adapts the stream to Wi-Fi conditions: bitrate first, then resolution, and frame rate only last.

import Foundation

/// What the client measured over the last interval.
public nonisolated struct NetworkSample: Hashable, Sendable {
    public var roundTripMilliseconds: Double
    /// Fraction of frames that arrived late or not at all, 0...1.
    public var lossRate: Double
    /// The round trip of an idle link. Wi-Fi power saving keeps it high on some devices; only time above it is queueing.
    public var baselineRoundTripMilliseconds: Double
    /// What arrived at the client lately; on a full link, its capacity.
    public var deliveredBitsPerSecond: Double?

    public init(roundTripMilliseconds: Double, lossRate: Double, baselineRoundTripMilliseconds: Double = 0,
                deliveredBitsPerSecond: Double? = nil) {
        self.roundTripMilliseconds = roundTripMilliseconds
        self.lossRate = lossRate
        self.baselineRoundTripMilliseconds = baselineRoundTripMilliseconds
        self.deliveredBitsPerSecond = deliveredBitsPerSecond
    }

    var queueingMilliseconds: Double { max(0, roundTripMilliseconds - baselineRoundTripMilliseconds) }
    var isCongested: Bool { lossRate > 0.02 || queueingMilliseconds > 60 }
    var isHealthy: Bool { lossRate < 0.005 && queueingMilliseconds < 15 }
}

public nonisolated struct BitratePolicy: Sendable {
    public var minimumBitrate = 1_500_000
    public var maximumBitrate = 80_000_000
    public var minimumScale = 0.5
    /// The frame rate the display and client can show; 120 on ProMotion.
    public var targetFramesPerSecond: Int

    public init(targetFramesPerSecond: Int = 60) {
        self.targetFramesPerSecond = targetFramesPerSecond
    }

    public func adjust(_ settings: StreamSettings, for sample: NetworkSample) -> StreamSettings {
        var next = settings
        if sample.isCongested {
            if settings.bitrate > minimumBitrate {
                var target = settings.bitrate * 7 / 10
                // Straight under what the link delivers, rather than many steps down from a ceiling far above it.
                if let delivered = sample.deliveredBitsPerSecond { target = min(target, Int(delivered * 0.8)) }
                next.bitrate = max(minimumBitrate, target)
            } else if settings.resolutionScale > minimumScale {
                next.resolutionScale = max(minimumScale, settings.resolutionScale - 0.125)
            } else if settings.framesPerSecond > 60 {
                next.framesPerSecond = 60
            } else {
                next.framesPerSecond = max(30, settings.framesPerSecond / 2)
            }
        } else if sample.isHealthy {
            // Recover in the reverse order: frame rate, then resolution, then bitrate.
            if settings.framesPerSecond < targetFramesPerSecond {
                next.framesPerSecond = min(targetFramesPerSecond, settings.framesPerSecond * 2)
            } else if settings.resolutionScale < 1 {
                next.resolutionScale = min(1, settings.resolutionScale + 0.125)
            } else {
                next.bitrate = min(maximumBitrate, settings.bitrate * 11 / 10)
            }
        }
        return next
    }
}
