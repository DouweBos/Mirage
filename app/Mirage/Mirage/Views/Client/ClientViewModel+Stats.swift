// Views/Client/ClientViewModel+Stats.swift
// Mirage
//
// Live numbers for the display being worked on: round trip, frame rate, bitrate and frames lost on the way.

import Foundation
import MirageKit

struct StreamStats: Equatable {
    /// Milliseconds there and back; nil until the first answer.
    var roundTrip: Double?
    var framesPerSecond: Double = 0
    var megabitsPerSecond: Double = 0
    /// Frames lost since the numbers were turned on.
    var dropped = 0
    var width = 0
    var height = 0
}

extension ClientViewModel {
    func setShowsStats(_ enabled: Bool) {
        showsStats = enabled
        defaults.set(enabled, forKey: MiragePreferences.Key.showsStats)
        if enabled, isConnected { startStats() } else { stopStats() }
    }

    func startStats() {
        statsTask?.cancel()
        stats = StreamStats()
        statsSample = nil
        sampleStats()
        statsTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: self?.statsInterval ?? .seconds(1))
                guard !Task.isCancelled else { return }
                self?.sampleStats()
            }
        }
    }

    func stopStats() {
        statsTask?.cancel()
        statsTask = nil
        stats = nil
    }

    /// Reads what arrived since the last sample and sends a ping; the pong fills in the round trip.
    func sampleStats(at now: ContinuousClock.Instant = .now) {
        guard showsStats, isConnected, let id = activeDisplayID, let channel = channel(for: id, role: .main) else { return }
        let counters = router.takeCounters(for: channel)
        defer {
            statsSample = (channel, now)
            connection.send(.ping(sentAt: Date().timeIntervalSinceReferenceDate))
        }
        // Counts from another pane, or from before the numbers were on, would skew the first second.
        guard let last = statsSample, last.channel == channel else { return }
        let seconds = max((now - last.at) / .seconds(1), 0.001)
        var next = stats ?? StreamStats()
        next.framesPerSecond = Double(counters.frames) / seconds
        next.megabitsPerSecond = Double(counters.bytes * 8) / seconds / 1_000_000
        next.dropped += counters.missed
        if counters.width > 0 { (next.width, next.height) = (counters.width, counters.height) }
        stats = next
    }

    func measuredRoundTrip(_ milliseconds: Double) {
        guard stats != nil else { return }
        stats?.roundTrip = milliseconds
    }
}
