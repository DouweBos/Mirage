// ClientPointerTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct ClientPointerTests {
    /// A laptop with an ultrawide to its right.
    private let displays = [
        DisplayInfo(id: 1, name: "Built-in", pixelWidth: 3024, pixelHeight: 1964, isMain: true,
                    frame: DisplayFrame(x: 0, y: 0, width: 1512, height: 982)),
        DisplayInfo(id: 2, name: "UltraWide", pixelWidth: 3440, pixelHeight: 1440,
                    frame: DisplayFrame(x: 1512, y: 0, width: 3440, height: 1440))
    ]

    private func connected() async throws -> (ClientViewModel, MockHostConnection) {
        let name = "MirageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let connection = MockHostConnection()
        connection.pairedHosts = MockData.hosts.map { var host = $0; host.isPaired = true; return host }
        connection.displays = displays
        let client = ClientViewModel(browser: MockHostBrowser(), connection: connection, clipboard: MockClipboard(), defaults: defaults)
        await client.start()
        await client.connect(to: try #require(client.hosts.first))
        return (client, connection)
    }

    private func pointerMoves(_ connection: MockHostConnection) -> [UInt32] {
        connection.sent.compactMap {
            if case let .input(.pointerMove(display, _, _)) = $0 { return display }
            return nil
        }
    }

    @Test func theStageFollowsTheMacPointerToAnotherDisplay() async throws {
        let (client, connection) = try await connected()
        #expect(client.selectedDisplayID == 1)
        client.followMacPointer(PointerPosition(display: 2, x: 0.2, y: 0.4))
        #expect(client.selectedDisplayID == 2)
        // Following isn't choosing: the pointer stays where the Mac put it.
        #expect(pointerMoves(connection).isEmpty)
    }

    @Test func inASplitThePointerFocusesItsPane() async throws {
        let (client, _) = try await connected()
        client.toggleSplit()
        client.followMacPointer(PointerPosition(display: 2, x: 0.5, y: 0.5))
        #expect(client.splitDisplay?.id == 2)
        #expect(client.activeDisplayID == 2)
    }

    @Test func choosingADisplayBringsThePointer() async throws {
        let (client, connection) = try await connected()
        client.followMacPointer(PointerPosition(display: 1, x: 0.1, y: 0.1))
        client.selectDisplay(2)
        #expect(pointerMoves(connection) == [2])
        #expect(client.macPointer == PointerPosition(display: 2, x: 0.5, y: 0.5))
    }

    @Test func pushingPastAnEdgeCrossesToTheNextDisplay() async throws {
        let (client, connection) = try await connected()
        #expect(client.crossEdge(from: 1, edge: .right, at: 0.5))
        #expect(pointerMoves(connection) == [2])
        #expect(client.selectedDisplayID == 2)
        // Nothing lies left of the laptop, so the view keeps the pointer.
        #expect(!client.crossEdge(from: 1, edge: .left, at: 0.5))
        #expect(pointerMoves(connection) == [2])
    }

    @Test func lateEchoesWhileDrivingDontSwitchBack() async throws {
        let (client, _) = try await connected()
        client.crossEdge(from: 1, edge: .right, at: 0.5)
        // Still driving a second later; a slow report from the old display arrives.
        client.drivenPointer = (2, ContinuousClock.now - .seconds(1))
        client.followMacPointer(PointerPosition(display: 1, x: 0.99, y: 0.5))
        #expect(client.selectedDisplayID == 2)
        // Once this device has let go, the Mac's own pointer leads again.
        client.drivenPointer = (2, ContinuousClock.now - .seconds(2))
        client.followMacPointer(PointerPosition(display: 1, x: 0.5, y: 0.5))
        #expect(client.selectedDisplayID == 1)
    }

    @Test func stackedPanesCrossTopToBottom() async throws {
        let (client, connection) = try await connected()
        client.setSplitAxis(.stacked)
        client.showSplit(with: 2)
        // The Mac has display 2 to the right, but on the iPad it's the pane below.
        #expect(client.crossEdge(from: 1, edge: .bottom, at: 0.3))
        #expect(client.macPointer == PointerPosition(display: 2, x: 0.3, y: 0.005))
        #expect(client.activeDisplayID == 2)
        client.drivenPointer = nil
        #expect(client.crossEdge(from: 2, edge: .top, at: 0.6))
        #expect(client.activeDisplayID == 1)
        // Nothing above the top pane, and the Mac's arrangement doesn't apply to the panes' sides.
        #expect(!client.crossEdge(from: 1, edge: .top, at: 0.5))
        #expect(!client.crossEdge(from: 1, edge: .right, at: 0.5))
        #expect(pointerMoves(connection).suffix(2) == [2, 1])
    }

    @Test func reportsFromBeforeACrossingDontPullTheStageBack() async throws {
        let (client, _) = try await connected()
        client.crossEdge(from: 1, edge: .right, at: 0.5)
        // Sent by the Mac while the pointer was still at the laptop's edge.
        client.followMacPointer(PointerPosition(display: 1, x: 0.999, y: 0.5))
        #expect(client.selectedDisplayID == 2)
    }

    @Test func eachDisplayKeepsItsZoom() async throws {
        let (client, _) = try await connected()
        client.rememberZoom(2.5, on: 1)
        client.rememberZoom(nil, on: 2)
        #expect(client.displayZooms == [1: 2.5])
        // Switching between fit and fill starts every display over.
        await client.handle(.toggleZoomToFill)
        #expect(client.displayZooms.isEmpty)
    }

    @Test func zoomToFillIsRemembered() async throws {
        let (client, _) = try await connected()
        #expect(!client.zoomsToFill)
        await client.handle(.toggleZoomToFill)
        #expect(client.zoomsToFill)
        #expect(client.defaults.bool(forKey: MiragePreferences.Key.zoomsToFill))
    }
}
