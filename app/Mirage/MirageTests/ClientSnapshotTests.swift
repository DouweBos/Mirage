// ClientSnapshotTests.swift
// MirageTests

import CoreGraphics
import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientSnapshotTests {
    private let store = MockSnapshotStore()

    private func makeClient() -> ClientViewModel {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        return ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), snapshots: store,
                               defaults: defaults)
    }

    private func pixel() -> CGImage {
        let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return context.makeImage()!
    }

    @Test func theLastMacUsedLeadsTheList() async throws {
        let client = makeClient()
        await client.start()
        #expect(client.featuredHost?.id == MockData.hosts[0].id)
        let second = try #require(client.hosts.first { $0.id == MockData.hosts[1].id })
        await client.connect(to: second)
        client.disconnect()
        #expect(client.featuredHost?.id == second.id)
        #expect(client.otherHosts.map(\.id) == [MockData.hosts[0].id])
    }

    @Test func aSessionLeavesASnapshotForItsMac() async throws {
        let client = makeClient()
        await client.start()
        let host = try #require(client.hosts.first)
        client.recordSnapshot(pixel())
        #expect(client.snapshot(of: host) == nil)
        await client.connect(to: host)
        client.recordSnapshot(pixel())
        #expect(client.snapshot(of: host) != nil)
        #expect(store.images[host.id] != nil)
        client.forget(host)
        #expect(client.snapshot(of: host) == nil)
    }
}
