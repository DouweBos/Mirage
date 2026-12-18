// ClientWindowTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientWindowTests {
    @Test func movingAWindowHereAsksForThisDevicesDisplay() async throws {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))

        await client.handle(.moveWindowHere)
        #expect(connection.sent.contains { if case .moveFocusedWindow = $0 { true } else { false } })
        // The display stays on for next time, as with the toggle.
        #expect(client.matchesDeviceResolution)
        #expect(defaults.bool(forKey: MiragePreferences.Key.matchesDeviceResolution))
    }
}
