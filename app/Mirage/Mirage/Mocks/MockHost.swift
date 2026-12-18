// Mocks/MockHost.swift
// Mirage
//
// Fixture Macs, displays and devices for previews, tests and `-MirageMockHost YES`.

import CoreGraphics
import Foundation
import MirageKit

enum MockData {
    static let pairingCode = PairingCode("123456")!

    static let displays = [
        DisplayInfo(id: 1, name: "Built-in Retina Display", pixelWidth: 3024, pixelHeight: 1964, refreshRate: 120, isMain: true),
        DisplayInfo(id: 2, name: "Studio Display", pixelWidth: 5120, pixelHeight: 2880)
    ]

    /// A 21:9 monitor, much wider than any iPad or iPhone in landscape.
    static let ultrawide = DisplayInfo(id: 3, name: "LG UltraWide", pixelWidth: 3440, pixelHeight: 1440, refreshRate: 160, isMain: true)

    static let hosts = [
        HostEndpoint(id: "a1b2c3d4e5f60718", name: "Studio Mac", serviceName: "Studio Mac", kind: .desktop),
        HostEndpoint(id: "0918f7e6d5c4b3a2", name: "MacBook Pro", serviceName: "MacBook Pro", kind: .laptop)
    ]

    static let hostInfo = HostInfo(hostName: "Studio Mac", macAddresses: ["3c:22:fb:00:00:01"], canCaptureScreen: true,
                                   canControlInput: true)

    static let pairingRequest = PairingRequest(id: UUID(), deviceName: "iPad Pro", code: pairingCode)

    static let trustedDevices = [
        TrustedPeer(publicKey: Data(repeating: 1, count: 32), name: "iPhone", pairedAt: Date(timeIntervalSince1970: 1_780_000_000))
    ]
}

final class MockDisplayProvider: DisplayProviderProtocol {
    var displays = MockData.displays

    func displayUpdates() -> AsyncStream<[DisplayInfo]> {
        AsyncStream { $0.yield(displays); $0.finish() }
    }
}

final class MockHostServer: HostServerProtocol {
    var events: [HostServerEvent] = [
        .advertising(.starting), .advertising(.advertising(name: "Studio Mac")),
        .trustedDevices(MockData.trustedDevices), .pairing(MockData.pairingRequest)
    ]
    private(set) var cancelledPairings = 0
    /// Each disconnect asked for, nil meaning every device.
    private(set) var disconnects: [String?] = []
    private(set) var forgotten: [String] = []

    func run() -> AsyncStream<HostServerEvent> {
        AsyncStream { continuation in
            events.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }

    func cancelPairing() { cancelledPairings += 1 }
    func disconnectClient(id: String?) { disconnects.append(id) }
    func forgetDevice(id: String) { forgotten.append(id) }
}

final class MockPermissions: HostPermissionsProtocol {
    var permissions = HostPermissions(canCaptureScreen: true, canControlInput: true)
    private(set) var requests: [String] = []

    func current() -> HostPermissions { permissions }
    func requestScreenCapture() { requests.append("screen"); permissions.canCaptureScreen = true }
    func requestInputControl() { requests.append("input"); permissions.canControlInput = true }
}

final class MockHostBrowser: HostBrowserProtocol {
    var hosts = MockData.hosts

    func hostUpdates() -> AsyncStream<[HostEndpoint]> {
        AsyncStream { $0.yield(hosts); $0.finish() }
    }
}

/// Accepts `MockData.pairingCode` and reports the fixture displays; records what the client sends.
final class MockHostConnection: HostConnectionProtocol {
    var code = MockData.pairingCode
    var displays = MockData.displays
    var failsToConnect = false
    /// Connecting never finishes, to show the connecting and reconnecting states.
    var hangs = false
    var pairedHosts: [HostEndpoint] = []
    private(set) var sent: [WireMessage] = []
    private(set) var sentFiles: [String] = []
    private(set) var disconnectCount = 0
    private(set) var woken: [String] = []
    private var pendingHost: HostEndpoint?
    private var continuation: AsyncStream<SessionEvent>.Continuation?

    func connect(to host: HostEndpoint) async throws -> ConnectStage {
        if failsToConnect { throw MirageError.hostUnreachable(name: host.name) }
        while hangs { try await Task.sleep(for: .seconds(1)) }
        guard pairedHosts.contains(where: { $0.id == host.id }) else {
            pendingHost = host
            return .needsCode
        }
        return .ready(MockData.hostInfo, displays)
    }

    func pair(code attempt: PairingCode) async throws -> ConnectStage {
        guard code == attempt, var host = pendingHost else { throw MirageError.pairingRejected }
        host.isPaired = true
        pairedHosts.append(host)
        return .ready(MockData.hostInfo, displays)
    }

    func events() -> AsyncStream<SessionEvent> {
        AsyncStream { self.continuation = $0 }
    }

    /// Lets tests play the Mac's side.
    func emit(_ event: SessionEvent) {
        continuation?.yield(event)
    }

    func send(_ message: WireMessage) {
        sent.append(message)
        if case .ping = message { emit(.roundTrip(3.4)) }
    }

    func sendFile(at url: URL, name: String) async throws { sentFiles.append(name) }

    func disconnect() {
        disconnectCount += 1
        continuation?.finish()
    }

    func forget(hostID: String) { pairedHosts.removeAll { $0.id == hostID } }
    func wake(_ host: HostEndpoint) { woken.append(host.id) }
}

final class MockClipboard: ClipboardProtocol {
    private(set) var written: [ClipboardItem] = []
    var contents: ClipboardItem?

    func changes() -> AsyncStream<ClipboardItem> { AsyncStream { $0.finish() } }
    func write(_ item: ClipboardItem) { written.append(item) }
    func read() -> ClipboardItem? { contents }
}

final class MockSnapshotStore: SnapshotStoreProtocol {
    var images: [String: CGImage] = [:]

    func loadAll() -> [String: CGImage] { images }
    func save(_ image: CGImage, for hostID: String) { images[hostID] = image }
    func remove(hostID: String) { images[hostID] = nil }
}
