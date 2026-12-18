// Views/Client/HostListView.swift
// Mirage

import MirageKit
import SwiftUI

/// The Macs running Mirage Host on this network.
struct HostListView: View {
    @Environment(ClientViewModel.self) private var client
    @State private var showsSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                if let message = client.notice {
                    Banner(symbol: "info.circle.fill", message: message, onDismiss: client.dismissNotice)
                }
                if let message = client.errorMessage {
                    Banner(symbol: "exclamationmark.triangle.fill", message: message, tone: .negative,
                           onDismiss: client.dismissError)
                }
                if client.hosts.isEmpty {
                    EmptyStateView(systemImage: "desktopcomputer", title: "Looking for your Mac…",
                                   subtitle: "Open Mirage Host on a Mac on this network.")
                        .card()
                } else {
                    VStack(spacing: 0) {
                        ForEach(client.hosts) { host in
                            HostRow(host: host, wake: { client.wake(host) }, connect: { Task { await client.connect(to: host) } })
                                .contextMenu {
                                    if host.isPaired {
                                        Button("Forget This Mac", systemImage: "trash", role: .destructive) { client.forget(host) }
                                    }
                                }
                            if host.id != client.hosts.last?.id { Divider() }
                        }
                    }
                    .panel()
                }
            }
            .frame(maxWidth: 560)
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .navigationTitle("Mirage")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showsSettings = true } label: { Image(systemName: "gear") }
                    .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showsSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showsSettings = false } }
                    }
            }
        }
    }
}

private struct HostRow: View {
    let host: HostEndpoint
    let wake: () -> Void
    let connect: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Button(action: connect) {
                HStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "desktopcomputer")
                        .font(.title2)
                        .foregroundStyle(host.isOnline ? Theme.accent : Theme.textSecondary)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host.name).font(.body.weight(.medium)).foregroundStyle(Theme.textPrimary)
                        Text(status).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !host.isOnline, !host.macAddresses.isEmpty {
                Button("Wake", action: wake).buttonStyle(.bordered)
            }
        }
        .padding(Theme.Spacing.lg)
    }

    private var status: String {
        switch (host.isOnline, host.isPaired) {
        case (true, true): "Paired"
        case (true, false): "Not paired yet"
        case (false, _): "Not on the network · asleep or off"
        }
    }
}

#Preview {
    NavigationStack { HostListView() }
        .environment(ClientViewModel.mock())
}
