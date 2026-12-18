// Views/Client/SessionStatusView.swift
// Mirage

import MirageKit
import SwiftUI

/// Connecting or reconnecting: the Mac, what's happening, and a way out.
struct SessionStatusView: View {
    let host: HostEndpoint
    let title: String
    let detail: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.lg) {
            HostBadge(host: host, size: 88)
                .padding(.bottom, Theme.Spacing.xs)
            VStack(spacing: Theme.Spacing.xs) {
                Text(title).font(.pageTitle).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                Text(detail).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            }
            ProgressView().controlSize(.large)
            Button(actionTitle, action: action).glassButtonStyle()
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: 380)
        .glassCard(padding: Theme.Spacing.lg)
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlowBackdrop())
    }
}

#Preview {
    SessionStatusView(host: MockData.hosts[1], title: "Reconnecting to MacBook Pro", detail: "The connection dropped. Trying again…",
                      actionTitle: "Stop") {}
}
