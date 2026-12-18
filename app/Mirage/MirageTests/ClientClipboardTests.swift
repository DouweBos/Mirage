// ClientClipboardTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientClipboardTests {
    @Test func pastingSendsTheClipboardThenCommandV() async throws {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        let clipboard = MockClipboard()
        clipboard.contents = .text("from the iPad")
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: clipboard, defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))

        client.pasteFromDevice()
        #expect(connection.sent.last == .clipboard(.text("from the iPad")))
        try await Task.sleep(for: .milliseconds(300))
        let keys = connection.sent.compactMap { message -> Bool? in
            if case let .input(.key(0x09, isDown, .command)) = message { return isDown }
            return nil
        }
        #expect(keys == [true, false])
    }
}
