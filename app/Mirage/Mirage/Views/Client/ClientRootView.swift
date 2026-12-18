// Views/Client/ClientRootView.swift
// Mirage
//
// The client's one window: the Macs on the network until one is connected, then its displays.

import MirageKit
import SwiftUI

struct ClientRootView: View {
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        Group {
            switch client.phase {
            case .browsing, .pairing:
                NavigationStack { HostListView() }
            case let .connecting(host):
                ProgressView("Connecting to \(host.name)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.background)
            case let .connected(host):
                DisplayStageView(host: host)
            }
        }
        .sheet(isPresented: Binding(get: { pairingHost != nil }, set: { if !$0 { client.cancelPairing() } })) {
            if let pairingHost { PairingSheet(host: pairingHost) }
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
