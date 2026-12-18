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

    @Test func followingFocusTurnsOnThisDevicesDisplayAndStopsWithIt() async throws {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))

        client.setFollowsFocus(true)
        #expect(client.matchesDeviceResolution)
        #expect(connection.sent.contains { if case .followFocus(.some) = $0 { true } else { false } })
        // Removing the display stops following, here and on the Mac.
        client.setMatchesDeviceResolution(false)
        #expect(!client.followsFocus)
        #expect(connection.sent.contains { if case .followFocus(nil) = $0 { true } else { false } })
    }

    @Test func hidingTheMacsScreenIsSentAndRemembered() async throws {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))

        client.setHidesMacScreen(true)
        #expect(connection.sent.last == .setCurtain(drawn: true))
        #expect(defaults.bool(forKey: MiragePreferences.Key.hidesMacScreen))
    }
}
