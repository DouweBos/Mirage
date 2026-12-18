// Views/Client/Hosts/HostListView.swift
// Mirage

import MirageKit
import SwiftUI

/// The Macs running Mirage Host on this network, as glass cards on a glow.
struct HostListView: View {
    @Environment(ClientViewModel.self) private var client
    @State private var showsSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                if client.hosts.isEmpty {
                    SearchingCard()
                } else {
                    Text("Your Macs")
                        .font(.sectionLabel)
                        .foregroundStyle(Theme.textSecondary)
                        .textCase(.uppercase)
                        .padding(.leading, Theme.Spacing.xs)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: Theme.Spacing.lg, alignment: .top)],
                              spacing: Theme.Spacing.lg) {
                        ForEach(client.hosts) { host in
                            HostCard(host: host, wake: { client.wake(host) }, connect: { Task { await client.connect(to: host) } })
                                .contextMenu {
                                    if host.isPaired {
                                        Button("Forget This Mac", systemImage: "trash", role: .destructive) { client.forget(host) }
                                    }
                                }
                        }
                    }
                }
            }
            .frame(maxWidth: 1000, alignment: .leading)
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .background(GlowBackdrop())
        .overlay(alignment: .bottom) { toasts }
        .animation(.spring(duration: 0.4), value: client.notice)
        .animation(.spring(duration: 0.4), value: client.errorMessage)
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

    private var isPairing: Bool {
        if case .pairing = client.phase { return true }
        return false
    }

    private var toasts: some View {
        VStack(spacing: Theme.Spacing.sm) {
            if let message = client.notice {
                GlassToast(symbol: "info.circle.fill", message: message, onDismiss: client.dismissNotice)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // The pairing sheet shows its own errors.
            if !isPairing, let message = client.errorMessage {
                GlassToast(symbol: "exclamationmark.triangle.fill", message: message, tone: .negative, onDismiss: client.dismissError)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(Theme.Spacing.lg)
    }
}

private struct HostCard: View {
    let host: HostEndpoint
    let wake: () -> Void
    let connect: () -> Void

    var body: some View {
        Button(action: connect) {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                HStack(alignment: .top) {
                    HostBadge(host: host)
                    Spacer()
                    if host.isOnline {
                        Image(systemName: "arrow.up.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 32, height: 32)
                            .glass(in: Circle())
                    }
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text(host.name).font(.cardTitle).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    HStack(spacing: 6) {
                        Circle().fill(host.statusColor).frame(width: 7, height: 7)
                        Text(host.statusDescription).font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                }
                if !host.isOnline, !host.macAddresses.isEmpty {
                    Button(action: wake) { Label("Wake", systemImage: "power").frame(maxWidth: .infinity) }
                        .glassButtonStyle()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(padding: Theme.Spacing.lg)
            .opacity(host.isOnline ? 1 : 0.8)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.glass, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityLabel("\(host.name), \(host.statusDescription)")
    }
}

/// While no Mac has answered yet.
private struct SearchingCard: View {
    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.variableColor.iterative.reversing)
                .frame(width: 84, height: 84)
                .glass(in: Circle())
                .padding(.bottom, Theme.Spacing.sm)
            Text("Looking for your Mac…").font(.cardTitle).foregroundStyle(Theme.textPrimary)
            Text("Open Mirage Host on a Mac on this network.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: 420)
        .glassCard()
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}

#Preview {
    NavigationStack { HostListView() }
        .environment(ClientViewModel.mock())
}
