// BitratePolicyTests.swift
// MirageKitTests

import Testing
@testable import MirageKit

struct BitratePolicyTests {
    private let congested = NetworkSample(roundTripMilliseconds: 60, lossRate: 0.05)
    private let healthy = NetworkSample(roundTripMilliseconds: 4, lossRate: 0)

    @Test func dropsBitrateThenResolutionBeforeFrameRate() {
        let policy = BitratePolicy(targetFramesPerSecond: 120)
        var settings = StreamSettings(framesPerSecond: 120, bitrate: 8_000_000)
        var scales: [Double] = []
        while settings.framesPerSecond == 120 {
            settings = policy.adjust(settings, for: congested)
            scales.append(settings.resolutionScale)
        }
        #expect(settings.bitrate == policy.minimumBitrate)
        #expect(settings.resolutionScale == policy.minimumScale)
        #expect(settings.framesPerSecond == 60)
        #expect(scales.contains(1) && scales.contains(0.75))
    }

    @Test func congestionCutsStraightUnderWhatTheLinkDelivers() {
        let policy = BitratePolicy()
        let settings = StreamSettings(bitrate: 40_000_000)
        var sample = congested
        sample.deliveredBitsPerSecond = 3_000_000
        #expect(policy.adjust(settings, for: sample).bitrate == 2_400_000)
    }

    @Test func recoversFrameRateFirst() {
        let policy = BitratePolicy(targetFramesPerSecond: 120)
        let degraded = StreamSettings(framesPerSecond: 60, resolutionScale: 0.5, bitrate: 4_000_000)
        let next = policy.adjust(degraded, for: healthy)
        #expect(next.framesPerSecond == 120)
        #expect(next.resolutionScale == 0.5)
    }

    @Test func leavesASteadyStreamAlone() {
        let policy = BitratePolicy()
        let settings = StreamSettings()
        #expect(policy.adjust(settings, for: NetworkSample(roundTripMilliseconds: 25, lossRate: 0.01)) == settings)
    }

    @Test func neverExceedsTheMaximumBitrate() {
        let policy = BitratePolicy()
        var settings = StreamSettings(bitrate: policy.maximumBitrate - 1)
        for _ in 0..<5 { settings = policy.adjust(settings, for: healthy) }
        #expect(settings.bitrate == policy.maximumBitrate)
    }

    @Test func aSlowButSteadyLinkIsNotCongestion() {
        let policy = BitratePolicy()
        let settings = StreamSettings()
        // An iPhone saving power answers in 70 ms even on an idle network.
        let sample = NetworkSample(roundTripMilliseconds: 80, lossRate: 0, baselineRoundTripMilliseconds: 70)
        #expect(policy.adjust(settings, for: sample).bitrate > settings.bitrate)
    }

    @Test func queueingAboveTheBaselineIsCongestion() {
        let policy = BitratePolicy()
        let settings = StreamSettings()
        let sample = NetworkSample(roundTripMilliseconds: 150, lossRate: 0, baselineRoundTripMilliseconds: 70)
        #expect(policy.adjust(settings, for: sample).bitrate < settings.bitrate)
    }
}
