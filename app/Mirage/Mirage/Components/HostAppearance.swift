// Components/HostAppearance.swift
// Mirage

import MirageKit
import SwiftUI

extension HostEndpoint {
    /// A laptop or desktop, so each Mac is recognisable at a glance; Macs that don't say are drawn as desktops.
    var symbolName: String {
        kind == .laptop ? "laptopcomputer" : "desktopcomputer"
    }

    /// Ties this Mac's screen together across the list, connecting and the stream.
    var screenHeroID: String { Self.screenHeroID(id) }

    static func screenHeroID(_ id: String) -> String { "screen-\(id)" }

    var statusDescription: String {
        switch (isOnline, isPaired) {
        case (true, true): "Ready"
        case (true, false): "New"
        case (false, _): "Asleep or off"
        }
    }

    var statusColor: Color {
        switch (isOnline, isPaired) {
        case (true, true): Theme.success
        case (true, false): Theme.accent
        case (false, _): Theme.textSecondary
        }
    }
}

/// A Mac's symbol on a glowing glass disc; the glow says it's on the network.
struct HostBadge: View {
    let host: HostEndpoint
    var size: CGFloat = 64

    var body: some View {
        Image(systemName: host.symbolName)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(host.isOnline ? Theme.accent : Theme.textSecondary)
            .frame(width: size, height: size)
            .background {
                if host.isOnline {
                    Circle().fill(Theme.accent.opacity(0.35)).blur(radius: size * 0.3)
                }
            }
            .glass(in: Circle())
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: Theme.Spacing.xl) {
        ForEach(MockData.hosts) { HostBadge(host: $0) }
        HostBadge(host: HostEndpoint(id: "x", name: "Mac mini", isPaired: true, macAddresses: ["aa"]))
    }
    .padding(40)
    .background(GlowBackdrop())
}
