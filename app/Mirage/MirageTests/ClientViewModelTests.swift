// ClientViewModelTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientViewModelTests {
    private func makeDefaults() -> UserDefaults {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func makeClient(connection: MockHostConnection = MockHostConnection(), defaults: UserDefaults? = nil,
                            launchAction: MirageAction? = nil) -> ClientViewModel {
        ClientViewModel(browser: MockHostBrowser(), connection: connection, defaults: defaults ?? makeDefaults(),
                        launchAction: launchAction)
    }

    @Test func aNewMacAsksForTheCodeFirst() async throws {
        let client = makeClient()
        await client.start()
        let host = try #require(client.hosts.first)
        await client.connect(to: host)
        #expect(client.phase == .pairing(host))
    }

    @Test func theRightCodePairsAndConnectsToTheMainDisplay() async throws {
        let defaults = makeDefaults()
        let client = makeClient(defaults: defaults)
        await client.start()
        let host = try #require(client.hosts.first)
        await client.connect(to: host)
        await client.submitPairingCode("123 456")
        #expect(client.isConnected)
        #expect(client.selectedDisplay?.isMain == true)

        // Trusted from now on: a new session connects without the code.
        let again = makeClient(defaults: defaults)
        await again.start()
        let trusted = try #require(again.hosts.first)
        #expect(trusted.isPaired)
        await again.connect(to: trusted)
        #expect(again.isConnected)
    }

    @Test func theWrongCodeStaysOnPairing() async throws {
        let client = makeClient()
        await client.start()
        let host = try #require(client.hosts.first)
        await client.connect(to: host)
        await client.submitPairingCode("000000")
        #expect(client.phase == .pairing(host))
        #expect(client.errorMessage != nil)
    }

    @Test func anUnreachableMacReturnsToTheList() async throws {
        let connection = MockHostConnection()
        connection.failsToConnect = true
        let client = makeClient(connection: connection)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))
        await client.submitPairingCode("123456")
        #expect(client.phase == .browsing)
        #expect(client.errorMessage != nil)
    }

    @Test func displaySwitchingWrapsAround() async throws {
        let defaults = makeDefaults()
        defaults.set(MockData.hosts.map(\.id), forKey: MiragePreferences.Key.trustedHostIDs)
        let client = makeClient(defaults: defaults, launchAction: .connectFirstHost)
        await client.start()
        #expect(client.isConnected)
        #expect(client.selectedDisplayID == 1)
        await client.handle(.nextDisplay)
        #expect(client.selectedDisplayID == 2)
        await client.handle(.nextDisplay)
        #expect(client.selectedDisplayID == 1)
        await client.handle(.previousDisplay)
        #expect(client.selectedDisplayID == 2)
    }

    @Test func disconnectClearsTheSession() async {
        let defaults = makeDefaults()
        defaults.set(MockData.hosts.map(\.id), forKey: MiragePreferences.Key.trustedHostIDs)
        let connection = MockHostConnection()
        let client = makeClient(connection: connection, defaults: defaults, launchAction: .connectFirstHost)
        await client.start()
        await client.handle(.toggleAllDisplays)
        #expect(client.showsAllDisplays)
        client.disconnect()
        #expect(client.phase == .browsing)
        #expect(client.displays.isEmpty)
        #expect(!client.showsAllDisplays)
        #expect(connection.disconnectCount == 1)
    }
}
