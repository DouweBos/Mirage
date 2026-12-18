// Views/Client/Hosts/HostListView.swift
// Mirage

import MirageKit
import SwiftUI

/// The Macs running Mirage Host on this network, as glass cards on a glow.
struct HostListView: View {
    @Environment(ClientViewModel.self) private var client
    @State private var showsSettings = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content
                    .padding(Theme.Spacing.xl)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
        .background(GlowBackdrop())
        .overlay(alignment: .bottom) { toasts }
        .animation(.spring(duration: 0.4), value: client.notice)
        .animation(.spring(duration: 0.4), value: client.errorMessage)
        .animation(.spring(duration: 0.5), value: client.hosts)
        .navigationTitle("Mirage")
        #if os(iOS)
        .toolbarTitleDisplayMode(.inline)
        #endif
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

    @ViewBuilder private var content: some View {
        if let featured = client.featuredHost {
            VStack(spacing: Theme.Spacing.xl) {
                FeaturedHostCard(host: featured, snapshot: client.snapshot(of: featured)) { connect(featured) }
                    .frame(maxWidth: 620)
                    .contextMenu { forgetButton(featured) }
                if !client.otherHosts.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        Text("Other Macs")
                            .font(.sectionLabel)
                            .foregroundStyle(Theme.textSecondary)
                            .textCase(.uppercase)
                            .padding(.leading, Theme.Spacing.xs)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.lg, alignment: .top),
                                                  count: 2),
                                  spacing: Theme.Spacing.lg) {
                            ForEach(client.otherHosts) { host in
                                HostTile(host: host, snapshot: client.snapshot(of: host)) { connect(host) }
                                    .contextMenu { forgetButton(host) }
                            }
                        }
                    }
                    .frame(maxWidth: 620)
                }
            }
        } else {
            SearchingCard()
        }
    }

    @ViewBuilder private func forgetButton(_ host: HostEndpoint) -> some View {
        if host.isPaired {
            Button("Forget This Mac", systemImage: "trash", role: .destructive) { client.forget(host) }
        }
    }

    private func connect(_ host: HostEndpoint) {
        Task { await client.connect(to: host) }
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

#Preview {
    NavigationStack { HostListView() }
        .environment(ClientViewModel.mock())
}
