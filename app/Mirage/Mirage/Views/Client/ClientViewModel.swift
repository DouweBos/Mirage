// Views/Client/ClientViewModel.swift
// Mirage
//
// The client's state: the Macs on the network, pairing, and which display it shows.

import Foundation
import MirageKit
import Observation

@MainActor
@Observable
final class ClientViewModel {
    enum Phase: Equatable {
        case browsing
        case pairing(HostEndpoint)
        case connecting(HostEndpoint)
        case connected(HostEndpoint)
    }

    private(set) var hosts: [HostEndpoint] = []
    private(set) var phase: Phase = .browsing
    private(set) var displays: [DisplayInfo] = []
    private(set) var selectedDisplayID: UInt32?
    private(set) var showsAllDisplays = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let browser: any HostBrowserProtocol
    @ObservationIgnored private let connection: any HostConnectionProtocol
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var pendingAction: MirageAction?

    init(browser: any HostBrowserProtocol, connection: any HostConnectionProtocol, defaults: UserDefaults = .standard,
         launchAction: MirageAction? = nil) {
        self.browser = browser
        self.connection = connection
        self.defaults = defaults
        self.pendingAction = launchAction
    }

    var isConnected: Bool {
        if case .connected = phase { return true }
        return false
    }

    var selectedDisplay: DisplayInfo? {
        displays.first { $0.id == selectedDisplayID }
    }

    private var trustedHostIDs: Set<String> {
        get { Set(defaults.stringArray(forKey: MiragePreferences.Key.trustedHostIDs) ?? []) }
        set { defaults.set(newValue.sorted(), forKey: MiragePreferences.Key.trustedHostIDs) }
    }

    func start() async {
        for await found in browser.hostUpdates() {
            let trusted = trustedHostIDs
            hosts = found.map { host in
                var host = host
                host.isPaired = trusted.contains(host.id)
                return host
            }
            if let action = pendingAction, !hosts.isEmpty {
                pendingAction = nil
                await handle(action)
            }
        }
    }

    /// A trusted Mac connects straight away; a new one asks for the code shown on it first.
    func connect(to host: HostEndpoint) async {
        errorMessage = nil
        if host.isPaired {
            await establish(host)
        } else {
            phase = .pairing(host)
        }
    }

    func submitPairingCode(_ code: String) async {
        guard case let .pairing(host) = phase else { return }
        do {
            try await connection.pair(with: host, code: code)
            trustedHostIDs.insert(host.id)
            hosts = hosts.map { $0.id == host.id ? HostEndpoint(id: $0.id, name: $0.name, isPaired: true, macAddress: $0.macAddress) : $0 }
            var paired = host
            paired.isPaired = true
            await establish(paired)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cancelPairing() {
        if case .pairing = phase { phase = .browsing }
        errorMessage = nil
    }

    func selectDisplay(_ id: UInt32) {
        selectedDisplayID = id
        showsAllDisplays = false
    }

    func selectNextDisplay() { stepDisplay(by: 1) }

    func selectPreviousDisplay() { stepDisplay(by: -1) }

    func toggleAllDisplays() {
        showsAllDisplays.toggle()
    }

    func disconnect() {
        connection.disconnect()
        displays = []
        selectedDisplayID = nil
        showsAllDisplays = false
        phase = .browsing
    }

    func dismissError() {
        errorMessage = nil
    }

    func handle(_ action: MirageAction) async {
        switch action {
        case .connectFirstHost: if let host = hosts.first { await connect(to: host) }
        case .nextDisplay: selectNextDisplay()
        case .previousDisplay: selectPreviousDisplay()
        case .toggleAllDisplays: toggleAllDisplays()
        case .disconnect: disconnect()
        case .regeneratePairingCode: break
        }
    }

    private func establish(_ host: HostEndpoint) async {
        phase = .connecting(host)
        do {
            displays = try await connection.connect(to: host)
            selectedDisplayID = (displays.first(where: \.isMain) ?? displays.first)?.id
            phase = .connected(host)
        } catch {
            errorMessage = error.localizedDescription
            phase = .browsing
        }
    }

    private func stepDisplay(by offset: Int) {
        guard isConnected, !displays.isEmpty else { return }
        let index = displays.firstIndex { $0.id == selectedDisplayID } ?? 0
        let next = (index + offset + displays.count) % displays.count
        selectDisplay(displays[next].id)
    }
}

extension ClientViewModel {
    static func live() -> ClientViewModel {
        ClientViewModel(browser: BonjourHostBrowser(), connection: UnimplementedHostConnection(), launchAction: LaunchOptions.action)
    }

    static func mock(defaults: UserDefaults = .standard) -> ClientViewModel {
        ClientViewModel(browser: MockHostBrowser(), connection: MockHostConnection(), defaults: defaults,
                        launchAction: LaunchOptions.action)
    }
}
