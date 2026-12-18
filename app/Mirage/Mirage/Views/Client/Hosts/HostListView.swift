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

/// While no Mac has answered yet.
private struct SearchingCard: View {
    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            RadarPulse()
                .padding(.bottom, Theme.Spacing.sm)
            Text("Looking for your Mac…").font(.heroTitle).foregroundStyle(Theme.textPrimary)
            Text("Open Mirage Host on a Mac on this network. It shows up here by itself.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: 440)
        .glassCard()
    }
}

/// Rings rippling out from the device while it listens for Macs. Driven by the clock rather than a repeating
/// animation, which would also pick up the card's own layout changes and drift.
private struct RadarPulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0 ..< 3, id: \.self) { ring in
                    let progress = reduceMotion ? 0.3 + Double(ring) * 0.25 : (time / 2.7 + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1.5)
                        .frame(width: 84, height: 84)
                        .scaleEffect(1 + progress * 1.1)
                        .opacity(1 - progress)
                }
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 84, height: 84)
                    .glass(in: Circle())
            }
        }
        .frame(width: 180, height: 180)
        .accessibilityHidden(true)
    }
}

#Preview {
    NavigationStack { HostListView() }
        .environment(ClientViewModel.mock())
}
