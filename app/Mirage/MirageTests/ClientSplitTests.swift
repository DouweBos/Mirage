// ClientSplitTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientSplitTests {
    private let third = DisplayInfo(id: 3, name: "Sidecar", pixelWidth: 2388, pixelHeight: 1668)

    private func connected() async throws -> (ClientViewModel, MockHostConnection) {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        connection.displays = MockData.displays + [third]
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))
        return (client, connection)
    }

    private func mainStreams(_ client: ClientViewModel) -> Set<UInt32> {
        Set(client.subscriptions.keys.filter { $0.role == .main }.map(\.displayID))
    }

    @Test func splittingStreamsTwoDisplays() async throws {
        let (client, _) = try await connected()
        client.toggleSplit()
        #expect(client.splitDisplay?.id == 2)
        #expect(mainStreams(client) == [1, 2])
        client.toggleSplit()
        #expect(client.splitDisplay == nil)
        #expect(mainStreams(client) == [1])
    }

    @Test func pickingADisplayFillsTheFocusedPane() async throws {
        let (client, _) = try await connected()
        client.toggleSplit()
        client.focusDisplay(2)
        client.pickDisplay(3)
        #expect(client.selectedDisplayID == 1)
        #expect(client.splitDisplay?.id == 3)
        #expect(client.activeDisplayID == 3)
        #expect(mainStreams(client) == [1, 3])
    }

    @Test func endingASplitKeepsThePaneInUse() async throws {
        let (client, _) = try await connected()
        client.toggleSplit()
        client.focusDisplay(2)
        client.endSplit()
        #expect(client.selectedDisplayID == 2)
        #expect(mainStreams(client) == [2])
    }

    @Test func theSplitDirectionIsRemembered() async throws {
        let (client, _) = try await connected()
        client.setSplitAxis(.stacked)
        let again = ClientViewModel(browser: MockHostBrowser(), connection: MockHostConnection(), clipboard: MockClipboard(),
                                    defaults: client.defaults)
        #expect(again.splitAxis == .stacked)
    }
}
