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
                            HostRow(host: host) { Task { await client.connect(to: host) } }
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
    let connect: () -> Void

    var body: some View {
        Button(action: connect) {
            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: "desktopcomputer")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(host.name).font(.body.weight(.medium)).foregroundStyle(Theme.textPrimary)
                    Text(host.isPaired ? "Paired" : "Not paired yet")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
            }
            .padding(Theme.Spacing.lg)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack { HostListView() }
        .environment(ClientViewModel.mock())
}
