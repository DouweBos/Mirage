// ClientShortcutTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientShortcutTests {
    private func client() -> (ClientViewModel, MockHostConnection) {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        return (ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults), connection)
    }

    @Test func connectsBeforeTheBrowserFindsAnything() async {
        let (client, _) = client()
        await client.connectFromShortcut(hostID: MockData.hosts[1].id)
        #expect(client.connectedHost?.id == MockData.hosts[1].id)
    }

    @Test func noMacNamedMeansTheLastOne() async {
        let (client, _) = client()
        await client.connect(to: client.shortcutHost(id: MockData.hosts[1].id)!)
        client.disconnect()
        await client.connectFromShortcut(hostID: nil)
        #expect(client.connectedHost?.id == MockData.hosts[1].id)
    }

    @Test func connectingAgainToTheSameMacStaysPut() async {
        let (client, connection) = client()
        await client.connectFromShortcut(hostID: MockData.hosts[0].id)
        await client.connectFromShortcut(hostID: MockData.hosts[0].id)
        #expect(connection.disconnectCount == 0)
    }

    @Test func unpairedMacsAreNotOffered() {
        let (client, connection) = client()
        connection.pairedHosts = []
        #expect(client.shortcutHost(id: nil) == nil)
        #expect(client.wakeFromShortcut(hostID: MockData.hosts[0].id) == nil)
    }
}
