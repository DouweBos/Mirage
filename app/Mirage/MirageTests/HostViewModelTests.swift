// HostViewModelTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct HostViewModelTests {
    @Test func startFollowsDisplaysAndTheServer() async {
        let host = HostViewModel.mock()
        await host.start()
        #expect(host.displays.map(\.id) == MockData.displays.map(\.id))
        #expect(host.displays.first?.isMain == true)
        #expect(host.advertising == .advertising(name: "Studio Mac"))
        #expect(host.pairingRequest?.code == MockData.pairingCode)
        #expect(host.trustedDevices.count == 1)
    }

    @Test func failedAdvertisingShowsAWarning() async {
        let server = MockHostServer()
        server.events = [.advertising(.starting), .advertising(.failed("No network"))]
        let host = HostViewModel(displayProvider: MockDisplayProvider(), server: server, permissions: MockPermissions())
        await host.start()
        #expect(host.statusSymbol == "display.trianglebadge.exclamationmark")
        #expect(host.menuBarGlyph == nil)
        #expect(host.statusText.contains("No network"))
    }

    @Test func aConnectedClientShowsInTheStatus() async {
        let server = MockHostServer()
        server.events = [.advertising(.advertising(name: "Studio Mac")),
                         .clients([ConnectedClient(id: "1", name: "iPad Pro", streamCount: 1)])]
        let host = HostViewModel(displayProvider: MockDisplayProvider(), server: server, permissions: MockPermissions())
        await host.start()
        #expect(host.statusText == "iPad Pro is connected")
        host.handle(.disconnect)
        #expect(server.disconnects == [nil])
    }

    @Test func twoDevicesAtOnceEachDisconnectOnTheirOwn() async {
        let server = MockHostServer()
        server.events = [.advertising(.advertising(name: "Studio Mac")),
                         .clients([ConnectedClient(id: "1", name: "iPad Pro", streamCount: 2),
                                   ConnectedClient(id: "2", name: "iPhone", streamCount: 1)])]
        let host = HostViewModel(displayProvider: MockDisplayProvider(), server: server, permissions: MockPermissions())
        await host.start()
        #expect(host.statusText == "iPad Pro and iPhone are connected")
        #expect(host.menuBarGlyph == .menuBarConnected)
        host.disconnectClient("2")
        #expect(server.disconnects == ["2"])
    }

    @Test func actionsReachTheServer() {
        let server = MockHostServer()
        let host = HostViewModel(displayProvider: MockDisplayProvider(), server: server, permissions: MockPermissions())
        host.handle(.cancelPairing)
        host.forgetDevice("abc")
        #expect(server.cancelledPairings == 1)
        #expect(server.forgotten == ["abc"])
    }

    @Test func missingPermissionsCanBeRequested() {
        let permissions = MockPermissions()
        permissions.permissions = HostPermissions(canCaptureScreen: false, canControlInput: false)
        let host = HostViewModel(displayProvider: MockDisplayProvider(), server: MockHostServer(), permissions: permissions)
        host.refreshPermissions()
        #expect(!host.permissions.isComplete)
        host.requestScreenCapture()
        host.requestInputControl()
        #expect(host.permissions.isComplete)
        #expect(permissions.requests == ["screen", "input"])
    }
}
