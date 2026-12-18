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
        ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(),
                        defaults: defaults ?? makeDefaults(), launchAction: launchAction)
    }

    private func pairedConnection() -> MockHostConnection {
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        return connection
    }

    @Test func aNewMacAsksForTheCodeFirst() async throws {
        let client = makeClient()
        await client.start()
        let host = try #require(client.hosts.first)
        await client.connect(to: host)
        #expect(client.phase == .pairing(host))
    }

    @Test func theRightCodePairsAndStreamsTheMainDisplay() async throws {
        let connection = MockHostConnection()
        let client = makeClient(connection: connection)
        await client.start()
        let host = try #require(client.hosts.first)
        await client.connect(to: host)
        await client.submitPairingCode("123 456")
        #expect(client.isConnected)
        #expect(client.selectedDisplay?.isMain == true)
        #expect(client.hosts.first?.isPaired == true)
        let subscribed = connection.sent.compactMap { message -> StreamRequest? in
            if case let .subscribe(request) = message { return request }
            return nil
        }
        #expect(subscribed.map(\.displayID) == [1])
        #expect(client.channel(for: 1, role: .main) == subscribed.first?.channel)
    }

    @Test func theWrongCodeAsksAgain() async throws {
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
        #expect(client.phase == .browsing)
        #expect(client.errorMessage != nil)
    }

    @Test func switchingDisplaysMovesTheStream() async throws {
        let connection = pairedConnection()
        let client = makeClient(connection: connection, launchAction: .connectFirstHost)
        await client.start()
        #expect(client.isConnected)
        #expect(client.selectedDisplayID == 1)
        let first = try #require(client.channel(for: 1, role: .main))
        await client.handle(.nextDisplay)
        #expect(client.selectedDisplayID == 2)
        #expect(connection.sent.contains(.unsubscribe(channel: first)))
        #expect(client.channel(for: 2, role: .main) != nil)
        await client.handle(.nextDisplay)
        #expect(client.selectedDisplayID == 1)
        await client.handle(.previousDisplay)
        #expect(client.selectedDisplayID == 2)
    }

    @Test func allDisplaysStreamsThumbnails() async {
        let client = makeClient(connection: pairedConnection(), launchAction: .connectFirstHost)
        await client.start()
        await client.handle(.toggleAllDisplays)
        #expect(client.channel(for: 1, role: .thumbnail) != nil)
        #expect(client.channel(for: 2, role: .thumbnail) != nil)
        #expect(client.channel(for: 1, role: .main) == nil)
    }

    @Test func aVirtualDisplayIsSelectedWhenItAppears() async {
        let connection = pairedConnection()
        let client = makeClient(connection: connection, launchAction: .connectFirstHost)
        await client.start()
        client.setMatchesDeviceResolution(true)
        let virtual = DisplayInfo(id: 9, name: "Mirage – iPad", pixelWidth: 2732, pixelHeight: 2048, isVirtual: true)
        client.displaysChanged(MockData.displays + [virtual])
        #expect(client.selectedDisplayID == 9)
        #expect(connection.sent.contains { if case .requestVirtualDisplay = $0 { true } else { false } })
    }

    @Test func clipboardFromTheMacIsWritten() async throws {
        let clipboard = MockClipboard()
        let connection = pairedConnection()
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: clipboard,
                                     defaults: makeDefaults(), launchAction: .connectFirstHost)
        await client.start()
        connection.emit(.clipboard(.text("hello")))
        try await Task.sleep(for: .milliseconds(50))
        #expect(clipboard.written == [.text("hello")])
    }

    @Test func aCleanCloseReturnsToTheListWithTheReason() async throws {
        let connection = pairedConnection()
        let client = makeClient(connection: connection, launchAction: .connectFirstHost)
        await client.start()
        connection.emit(.notice("The Mac went to sleep."))
        connection.emit(.closed(nil))
        try await Task.sleep(for: .milliseconds(50))
        #expect(client.phase == .browsing)
        #expect(client.errorMessage == "The Mac went to sleep.")
    }

    @Test func disconnectClearsTheSession() async {
        let connection = pairedConnection()
        let client = makeClient(connection: connection, launchAction: .connectFirstHost)
        await client.start()
        await client.handle(.toggleAllDisplays)
        #expect(client.showsAllDisplays)
        client.disconnect()
        #expect(client.phase == .browsing)
        #expect(client.displays.isEmpty)
        #expect(!client.showsAllDisplays)
        #expect(connection.disconnectCount >= 1)
    }

    @Test func offlinePairedMacsAreListed() async {
        let connection = MockHostConnection()
        let asleep = HostEndpoint(id: "ffff", name: "Office Mac", isPaired: true, macAddresses: ["aa:bb:cc:dd:ee:ff"])
        connection.pairedHosts = [asleep]
        let client = makeClient(connection: connection)
        await client.start()
        #expect(client.hosts.contains { $0.id == "ffff" && !$0.isOnline })
        client.wake(asleep)
        #expect(connection.woken == ["ffff"])
    }
}
