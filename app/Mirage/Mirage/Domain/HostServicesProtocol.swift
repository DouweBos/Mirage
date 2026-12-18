// Domain/HostServicesProtocol.swift
// Mirage
//
// What the view models depend on, so previews and tests run on mocks without a network or displays.

import CoreGraphics
import Foundation
import MirageKit

// MARK: - Host (macOS)

/// The Mac's displays, re-sent whenever they change (plugged in, rearranged, resolution changed).
protocol DisplayProviderProtocol: AnyObject {
    func displayUpdates() -> AsyncStream<[DisplayInfo]>
}

enum AdvertisingState: Equatable {
    case starting
    case advertising(name: String)
    case failed(String)
}

/// A device waiting for its user to type the code the Mac shows.
struct PairingRequest: Equatable, Identifiable {
    let id: UUID
    let deviceName: String
    let code: PairingCode
}

/// The iPhone or iPad currently connected; one at a time.
struct ConnectedClient: Equatable {
    let id: String
    let name: String
    var streamCount: Int
}

enum HostServerEvent: Equatable {
    case advertising(AdvertisingState)
    case pairing(PairingRequest?)
    /// Every device with a session, oldest first.
    case clients([ConnectedClient])
    case trustedDevices([TrustedPeer])
}

/// Makes the Mac findable, accepts connections, pairs new devices and runs the session.
protocol HostServerProtocol: AnyObject {
    func run() -> AsyncStream<HostServerEvent>
    func cancelPairing()
    /// Ends one device's session, or every session when nil.
    func disconnectClient(id: String?)
    func forgetDevice(id: String)
}

struct HostPermissions: Equatable {
    var canCaptureScreen: Bool
    var canControlInput: Bool

    var isComplete: Bool { canCaptureScreen && canControlInput }
}

/// Screen Recording and Accessibility, which the Mac grants per app in System Settings.
protocol HostPermissionsProtocol: AnyObject {
    func current() -> HostPermissions
    func requestScreenCapture()
    func requestInputControl()
}

// MARK: - Client (iPhone and iPad)

/// Finds Macs running Mirage Host on the LAN.
protocol HostBrowserProtocol: AnyObject {
    func hostUpdates() -> AsyncStream<[HostEndpoint]>
}

/// Where a connection stands once it reaches the Mac.
enum ConnectStage: Equatable {
    /// First time with this Mac: the user types the code it shows.
    case needsCode
    case ready(HostInfo, [DisplayInfo])
}

enum SessionEvent: Equatable {
    case displays([DisplayInfo])
    case streamStarted(StreamDescription)
    case streamEnded(channel: UInt8)
    case notice(String)
    case clipboard(ClipboardItem)
    case pointer(PointerPosition)
    /// Milliseconds a ping took to come back.
    case roundTrip(Double)
    /// The connection ended; nil when it closed cleanly.
    case closed(String?)
}

/// One session with a Mac. Video goes straight to the `VideoRouter`, audio to the player, off the main actor.
protocol HostConnectionProtocol: AnyObject {
    /// The Macs paired before, online or not.
    var pairedHosts: [HostEndpoint] { get }
    func connect(to host: HostEndpoint) async throws -> ConnectStage
    func pair(code: PairingCode) async throws -> ConnectStage
    /// The current session's events, until it closes.
    func events() -> AsyncStream<SessionEvent>
    func send(_ message: WireMessage)
    /// Sends a file in pieces, waiting while the connection is backed up so video keeps flowing.
    func sendFile(at url: URL, name: String) async throws
    func disconnect()
    func forget(hostID: String)
    func wake(_ host: HostEndpoint)
}

/// The last picture of each Mac's screen, so the host list can show Macs as they were left.
protocol SnapshotStoreProtocol: AnyObject {
    func loadAll() -> [String: CGImage]
    func save(_ image: CGImage, for hostID: String)
    func remove(hostID: String)
}

/// The system pasteboard, watched for copies and written with what the other side copied.
protocol ClipboardProtocol: AnyObject {
    /// Copies made on this device, as they happen; where reading would ask the user (iOS), none.
    func changes() -> AsyncStream<ClipboardItem>
    func write(_ item: ClipboardItem)
    /// What's on the clipboard now; only for a paste the user asked for.
    func read() -> ClipboardItem?
}
