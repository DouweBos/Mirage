// Views/Host/HostMenuView.swift
// Mirage
//
// The menu bar window: status, the pairing code and the displays an iPhone or iPad can show.

import MirageKit
import SwiftUI

struct HostMenuView: View {
    @Environment(HostViewModel.self) private var host
    #if os(macOS)
    @Environment(AppUpdater.self) private var updater
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header
            if !host.permissions.isComplete { PermissionsCard() }
            if let request = host.pairingRequest {
                PairingCodeCard(request: request, cancel: host.cancelPairing)
            } else if let client = host.client {
                ConnectedClientCard(client: client, disconnect: host.disconnectClient)
            } else {
                pairingHint
            }
            displaysCard
            footer
        }
        .padding(Theme.Spacing.md)
        .frame(width: 320)
        .background(Theme.background)
        .onAppear(perform: host.refreshPermissions)
    }

    private var header: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: host.statusSymbol)
                .font(.title2)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Mirage Host").font(.cardTitle).foregroundStyle(Theme.textPrimary)
                Text(host.statusText)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
    }

    private var pairingHint: some View {
        Label("To add an iPhone or iPad, open Mirage on it and choose this Mac. A code appears here.",
              systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: Theme.Spacing.md)
    }

    private var displaysCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("Displays").font(.sectionLabel).foregroundStyle(Theme.textSecondary)
            if host.displays.isEmpty {
                Text("No displays found.").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            ForEach(host.displays) { DisplayRow(display: $0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: Theme.Spacing.md)
    }

    private var footer: some View {
        HStack {
            #if os(macOS)
            SettingsLink { Text("Settings…") }
            Button("Check for Updates…", action: updater.checkForUpdates)
                .disabled(!updater.canCheckForUpdates)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
            #endif
        }
        .controlSize(.small)
    }
}

#Preview {
    HostMenuView()
        .environment(HostViewModel.mock())
    #if os(macOS)
        .environment(AppUpdater())
    #endif
}
