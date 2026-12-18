// Views/Client/SessionStatusView.swift
// Mirage

import MirageKit
import SwiftUI

/// Connecting or reconnecting: the Mac's screen as it was left, what's happening, and a way out.
/// The screen is the same picture as on its card, so tapping a card reads as walking up to that Mac.
struct SessionStatusView: View {
    let host: HostEndpoint
    var snapshot: CGImage?
    let title: String
    let detail: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            ScreenArt(host: host, image: snapshot, cornerRadius: 22, isBusy: true)
                .overlay {
                    ProgressView()
                        .controlSize(.large)
                        .frame(width: 72, height: 72)
                        .glass(in: Circle())
                }
                .padding(10)
                .glass(in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .hero(host.screenHeroID)
                .frame(maxWidth: 520)
            VStack(spacing: Theme.Spacing.xs) {
                Text(title).font(.heroTitle).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                Text(detail).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            }
            Button(action: action) { Text(actionTitle).padding(.horizontal, Theme.Spacing.md) }
                .glassButtonStyle()
                .controlSize(.large)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlowBackdrop())
    }
}

#Preview {
    SessionStatusView(host: MockData.hosts[1], title: "Reconnecting to MacBook Pro", detail: "The connection dropped. Trying again…",
                      actionTitle: "Stop") {}
}
