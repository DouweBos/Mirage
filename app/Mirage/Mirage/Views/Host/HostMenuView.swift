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
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            ForEach(host.clients, id: \.id) { client in
                ConnectedClientCard(client: client) { host.disconnectClient(client.id) }
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            if host.pairingRequest == nil, host.clients.isEmpty {
                pairingHint
            }
            displaysCard
            footer
        }
        .padding(Theme.Spacing.md)
        .frame(width: 340)
        // Still: the menu stays open next to a running stream and shouldn't cost it frames.
        .background(GlowBackdrop(isAnimated: false))
        .animation(.smooth(duration: 0.35), value: host.pairingRequest?.code)
        .animation(.smooth(duration: 0.35), value: host.clients.map(\.id))
        .onAppear(perform: host.refreshPermissions)
    }

    private var header: some View {
        HStack(spacing: Theme.Spacing.md) {
            GlassIcon(symbol: host.statusSymbol, tint: statusColor.opacity(0.18), size: 46, color: statusColor)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(Theme.background, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 2) {
                Text("Mirage Host").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Theme.textPrimary)
                Text(host.statusText)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
    }

    private var statusColor: Color {
        if case .failed = host.advertising { return Theme.danger }
        return host.clients.isEmpty ? Theme.accent : Theme.success
    }

    private var pairingHint: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            Image(systemName: "ipad.and.iphone")
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
            Text("To add an iPhone or iPad, open Mirage on it and choose this Mac. A code appears here.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: Theme.Spacing.md, cornerRadius: 20)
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
        .glassCard(padding: Theme.Spacing.md, cornerRadius: 20)
    }

    private var footer: some View {
        HStack(spacing: Theme.Spacing.sm) {
            #if os(macOS)
            SettingsLink { GlassIcon(symbol: "gearshape", size: 34) }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            GlassIconButton(symbol: "arrow.triangle.2.circlepath", label: "Check for Updates", size: 34,
                            action: updater.checkForUpdates)
                .disabled(!updater.canCheckForUpdates)
            Spacer()
            Button("Quit Mirage Host") { NSApplication.shared.terminate(nil) }
                .font(.caption.weight(.medium))
                .glassButtonStyle()
                .controlSize(.small)
            #endif
        }
    }
}

#Preview {
    HostMenuView()
        .environment(HostViewModel.mock())
    #if os(macOS)
        .environment(AppUpdater())
    #endif
}
