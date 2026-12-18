// Views/Host/HostViewModel.swift
// Mirage
//
// Mirage Host's state: whether the Mac is findable, a pending pairing, the connected devices and permissions.

import DeveloperToolsSupport
import Foundation
import MirageKit
import Observation

@MainActor
@Observable
final class HostViewModel {
    private(set) var advertising: AdvertisingState = .starting
    private(set) var displays: [DisplayInfo] = []
    private(set) var pairingRequest: PairingRequest?
    private(set) var clients: [ConnectedClient] = []
    private(set) var trustedDevices: [TrustedPeer] = []
    private(set) var permissions = HostPermissions(canCaptureScreen: true, canControlInput: true)

    @ObservationIgnored private let displayProvider: any DisplayProviderProtocol
    @ObservationIgnored private let server: any HostServerProtocol
    @ObservationIgnored private let permissionChecker: any HostPermissionsProtocol
    @ObservationIgnored private var isStarted = false

    init(displayProvider: any DisplayProviderProtocol, server: any HostServerProtocol, permissions: any HostPermissionsProtocol) {
        self.displayProvider = displayProvider
        self.server = server
        permissionChecker = permissions
    }

    var statusSymbol: String {
        if case .failed = advertising { return "display.trianglebadge.exclamationmark" }
        return clients.isEmpty ? "display" : "display.and.arrow.down"
    }

    /// The menu bar shows the app icon's glyph; a failure shows the warning symbol instead.
    var menuBarGlyph: ImageResource? {
        if case .failed = advertising { return nil }
        return clients.isEmpty ? .menuBarWaiting : .menuBarConnected
    }

    var statusText: String {
        switch clients.count {
        case 0: break
        case 1: return "\(clients[0].name) is connected"
        case 2: return "\(clients[0].name) and \(clients[1].name) are connected"
        default: return "\(clients.count) devices are connected"
        }
        switch advertising {
        case .starting: return "Starting…"
        case let .advertising(name): return "Waiting for an iPhone or iPad · visible as \(name)"
        case let .failed(message): return "Not visible on the network: \(message)"
        }
    }

    /// Follows the server and displays until the app quits; returns early only when both streams end (mocks).
    func start() async {
        guard !isStarted else { return }
        isStarted = true
        refreshPermissions()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.followDisplays() }
            group.addTask { await self.followServer() }
        }
    }

    func cancelPairing() {
        server.cancelPairing()
    }

    /// Ends one device's session, or all of them when nil.
    func disconnectClient(_ id: String? = nil) {
        server.disconnectClient(id: id)
    }

    func forgetDevice(_ id: String) {
        server.forgetDevice(id: id)
    }

    /// Re-read when the menu opens: the user may have just granted access in System Settings.
    func refreshPermissions() {
        permissions = permissionChecker.current()
    }

    func requestScreenCapture() {
        permissionChecker.requestScreenCapture()
        refreshPermissions()
    }

    func requestInputControl() {
        permissionChecker.requestInputControl()
        refreshPermissions()
    }

    func handle(_ action: MirageAction) {
        switch action {
        case .cancelPairing: cancelPairing()
        case .disconnect: disconnectClient()
        default: break
        }
    }

    private func followDisplays() async {
        for await displays in displayProvider.displayUpdates() {
            self.displays = displays.sorted { $0.isMain && !$1.isMain }
        }
    }

    private func followServer() async {
        for await event in server.run() {
            switch event {
            case let .advertising(state): advertising = state
            case let .pairing(request): pairingRequest = request
            case let .clients(clients): self.clients = clients
            case let .trustedDevices(devices): trustedDevices = devices.sorted { $0.pairedAt > $1.pairedAt }
            }
        }
    }
}

extension HostViewModel {
    static func mock() -> HostViewModel {
        HostViewModel(displayProvider: MockDisplayProvider(), server: MockHostServer(), permissions: MockPermissions())
    }

    #if os(macOS)
    static func live() -> HostViewModel {
        let displays = SystemDisplayProvider()
        let permissions = SystemPermissions()
        let server = HostServer(services: .live(displays: SystemDisplayProvider(), permissions: permissions))
        return HostViewModel(displayProvider: displays, server: server, permissions: permissions)
    }
    #endif
}
