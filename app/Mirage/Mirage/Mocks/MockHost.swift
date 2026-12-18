// Mocks/MockHost.swift
// Mirage
//
// Fixture Macs and displays for previews, tests and `-MirageMockHost YES`.

import Foundation
import MirageKit

enum MockData {
    static let pairingCode = PairingCode("123456")!

    static let displays = [
        DisplayInfo(id: 1, name: "Built-in Retina Display", pixelWidth: 3024, pixelHeight: 1964, refreshRate: 120, isMain: true),
        DisplayInfo(id: 2, name: "Studio Display", pixelWidth: 5120, pixelHeight: 2880),
    ]

    static let hosts = [
        HostEndpoint(id: "Studio Mac", name: "Studio Mac"),
        HostEndpoint(id: "MacBook Pro", name: "MacBook Pro"),
    ]
}

final class MockDisplayProvider: DisplayProviderProtocol {
    var displays = MockData.displays

    func displayUpdates() -> AsyncStream<[DisplayInfo]> {
        AsyncStream { $0.yield(displays); $0.finish() }
    }
}

final class MockHostAdvertiser: HostAdvertiserProtocol {
    var states: [AdvertisingState] = [.starting, .advertising(name: "Studio Mac")]

    func advertise() -> AsyncStream<AdvertisingState> {
        AsyncStream { continuation in
            states.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}

final class MockHostBrowser: HostBrowserProtocol {
    var hosts = MockData.hosts

    func hostUpdates() -> AsyncStream<[HostEndpoint]> {
        AsyncStream { $0.yield(hosts); $0.finish() }
    }
}

final class MockHostConnection: HostConnectionProtocol {
    var code = MockData.pairingCode
    var displays = MockData.displays
    var failsToConnect = false
    private(set) var pairedHostIDs: [String] = []
    private(set) var disconnectCount = 0

    func pair(with host: HostEndpoint, code attempt: String) async throws {
        guard code.matches(attempt) else { throw MirageError.pairingRejected }
        pairedHostIDs.append(host.id)
    }

    func connect(to host: HostEndpoint) async throws -> [DisplayInfo] {
        if failsToConnect { throw MirageError.hostUnreachable(name: host.name) }
        return displays
    }

    func disconnect() {
        disconnectCount += 1
    }
}
