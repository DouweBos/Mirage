// Domain/HostServicesProtocol.swift
// Mirage
//
// What the view models depend on, so previews and tests run on mocks without a network or displays.

import Foundation
import MirageKit

/// The Mac's displays, re-sent whenever they change (plugged in, rearranged, resolution changed).
protocol DisplayProviderProtocol: AnyObject {
    func displayUpdates() -> AsyncStream<[DisplayInfo]>
}

enum AdvertisingState: Equatable {
    case starting
    case advertising(name: String)
    case failed(String)
}

/// Makes the Mac findable on the LAN.
protocol HostAdvertiserProtocol: AnyObject {
    func advertise() -> AsyncStream<AdvertisingState>
}

/// Finds Macs running Mirage Host on the LAN.
protocol HostBrowserProtocol: AnyObject {
    func hostUpdates() -> AsyncStream<[HostEndpoint]>
}

/// One session with a host: pairing, then the display list and stream.
protocol HostConnectionProtocol: AnyObject {
    func pair(with host: HostEndpoint, code: String) async throws
    func connect(to host: HostEndpoint) async throws -> [DisplayInfo]
    func disconnect()
}
