// ClientStatsTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientStatsTests {
    private func connected() async throws -> ClientViewModel {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        client.statsInterval = .seconds(600)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))
        return client
    }

    @Test func aSecondOfVideoBecomesRatesAndLosses() async throws {
        let client = try await connected()
        client.setShowsStats(true)
        let display = try #require(client.activeDisplayID)
        let channel = try #require(client.channel(for: display, role: .main))
        let start = ContinuousClock.now
        client.sampleStats(at: start)
        for sequence in UInt32(1)...30 where sequence != 10 {
            client.router.deliver(VideoPacket(channel: channel, codec: .hevc, isKeyframe: false, sequence: sequence, timestamp: 0,
                                              width: 1920, height: 1080, data: Data(count: 12_500)))
        }
        client.sampleStats(at: start + .seconds(1))
        let stats = try #require(client.stats)
        #expect(stats.framesPerSecond == 29)
        #expect(abs(stats.megabitsPerSecond - 2.9) < 0.001)
        #expect(stats.dropped == 1)
        #expect(stats.width == 1920)
        // The mock answers each ping straight away.
        try await Task.sleep(for: .milliseconds(50))
        #expect(client.stats?.roundTrip == 3.4)
    }

    @Test func turningStatsOffClearsThem() async throws {
        let client = try await connected()
        client.setShowsStats(true)
        #expect(client.stats != nil)
        client.setShowsStats(false)
        #expect(client.stats == nil)
    }
}
