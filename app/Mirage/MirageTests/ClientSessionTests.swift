// ClientSessionTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientSessionTests {
    private let defaults: UserDefaults = {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()

    private func connected(displays: [DisplayInfo] = MockData.displays) async throws -> (ClientViewModel, MockHostConnection) {
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        connection.displays = displays
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))
        return (client, connection)
    }

    @Test func aNewLaunchPicksUpTheSplitAndZooms() async throws {
        let (first, _) = try await connected()
        let other = try #require(MockData.displays.last?.id)
        first.selectDisplay(other)
        first.toggleSplit()
        first.focusDisplay(other)
        first.rememberZoom(1.8, on: other)
        let split = first.splitDisplayID
        first.disconnect()

        let (second, _) = try await connected()
        #expect(second.selectedDisplayID == other)
        #expect(second.splitDisplayID == split)
        #expect(second.focusedDisplayID == other)
        #expect(second.displayZooms == [other: 1.8])
    }

    @Test func displaysTheMacNoLongerHasAreDropped() async throws {
        let (first, _) = try await connected()
        let other = try #require(MockData.displays.last?.id)
        first.selectDisplay(other)
        first.disconnect()

        let main = try #require(MockData.displays.first)
        let (second, _) = try await connected(displays: [main])
        #expect(second.selectedDisplayID == main.id)
        #expect(second.splitDisplayID == nil)
    }
}
