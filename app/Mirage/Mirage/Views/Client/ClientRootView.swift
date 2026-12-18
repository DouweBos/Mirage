// Views/Client/ClientRootView.swift
// Mirage
//
// The client's one window: the Macs on the network until one is connected, then its displays.

import MirageKit
import SwiftUI

struct ClientRootView: View {
    @Environment(ClientViewModel.self) private var client
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var hero

    var body: some View {
        ZStack {
            switch client.phase {
            case .browsing, .pairing:
                NavigationStack { HostListView() }
                    .transition(.opacity)
            case let .connecting(host):
                status(host, title: "Connecting to \(host.name)", detail: "Setting up an encrypted session…", action: "Cancel")
            case let .connected(host):
                DisplayStageView(host: host)
                    .transition(.opacity.combined(with: .scale(scale: 1.03)))
            case let .reconnecting(host):
                status(host, title: "Reconnecting to \(host.name)", detail: "The connection dropped. Trying again…", action: "Stop")
            }
        }
        .environment(\.heroNamespace, hero)
        .animation(.smooth(duration: 0.5), value: client.phase)
        .sensoryFeedback(.success, trigger: client.isConnected) { _, connected in connected }
        .sheet(isPresented: Binding(get: { pairingHost != nil }, set: { if !$0 { client.cancelPairing() } })) {
            if let pairingHost { PairingSheet(host: pairingHost) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: client.sceneDidEnterBackground()
            case .active: Task { await client.sceneDidBecomeActive() }
            default: break
            }
        }
    }

    private func status(_ host: HostEndpoint, title: String, detail: String, action: String) -> some View {
        SessionStatusView(host: host, snapshot: client.snapshot(of: host), title: title, detail: detail, actionTitle: action,
                          action: client.disconnect)
            .transition(.opacity)
    }

    private var pairingHost: HostEndpoint? {
        if case let .pairing(host) = client.phase { return host }
        return nil
    }
}

#Preview {
    ClientRootView()
        .environment(ClientViewModel.mock())
}
