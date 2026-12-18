// Views/Client/ClientRootView.swift
// Mirage
//
// The client's one window: the Macs on the network until one is connected, then its displays.

import MirageKit
import SwiftUI

struct ClientRootView: View {
    @Environment(ClientViewModel.self) private var client
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch client.phase {
            case .browsing, .pairing:
                NavigationStack { HostListView() }
            case let .connecting(host):
                SessionStatusView(host: host, title: "Connecting to \(host.name)", detail: "Setting up an encrypted session…",
                                  actionTitle: "Cancel", action: client.disconnect)
            case let .connected(host):
                DisplayStageView(host: host)
            case let .reconnecting(host):
                SessionStatusView(host: host, title: "Reconnecting to \(host.name)", detail: "The connection dropped. Trying again…",
                                  actionTitle: "Stop", action: client.disconnect)
            }
        }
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

    private var pairingHost: HostEndpoint? {
        if case let .pairing(host) = client.phase { return host }
        return nil
    }
}

#Preview {
    ClientRootView()
        .environment(ClientViewModel.mock())
}
