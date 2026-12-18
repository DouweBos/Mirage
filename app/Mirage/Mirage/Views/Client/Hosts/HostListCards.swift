// Views/Client/Hosts/HostListCards.swift
// Mirage

import MirageKit
import SwiftUI

/// The Mac you most likely want, large: its screen as you left it and one obvious way in.
struct FeaturedHostCard: View {
    let host: HostEndpoint
    let snapshot: CGImage?
    let connect: () -> Void

    var body: some View {
        Button(action: connect) {
            VStack(spacing: 0) {
                ScreenArt(host: host, image: snapshot, cornerRadius: 22)
                    .hero(host.screenHeroID)
                HStack(spacing: Theme.Spacing.md) {
                    HostBadge(host: host, size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host.name).font(.cardTitle).foregroundStyle(Theme.textPrimary).lineLimit(1)
                        HostStatus(host: host)
                    }
                    Spacer(minLength: Theme.Spacing.sm)
                    Label(actionTitle, systemImage: actionSymbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, Theme.Spacing.lg)
                        .frame(height: 40)
                        .background(Capsule().fill(host.isOnline ? Theme.accent : Theme.textSecondary))
                        .fixedSize()
                }
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.xs)
            }
            .padding(10)
            .glass(in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityLabel("\(host.name), \(host.statusDescription)")
        .accessibilityHint(actionTitle)
    }

    private var actionTitle: String {
        if !host.isOnline { return host.macAddresses.isEmpty ? "Try" : "Wake" }
        return host.isPaired ? "Connect" : "Pair"
    }

    private var actionSymbol: String {
        if !host.isOnline { return "power" }
        return host.isPaired ? "arrow.up.right" : "lock.open"
    }
}

/// Every other Mac, smaller.
struct HostTile: View {
    let host: HostEndpoint
    let snapshot: CGImage?
    let connect: () -> Void

    var body: some View {
        Button(action: connect) {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                ScreenArt(host: host, image: snapshot, cornerRadius: 16, followsScreenShape: false)
                    .hero(host.screenHeroID)
                VStack(alignment: .leading, spacing: 2) {
                    Label(host.name, systemImage: host.symbolName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    HostStatus(host: host)
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            }
            .padding(8)
            .glass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityLabel("\(host.name), \(host.statusDescription)")
    }
}

struct HostStatus: View {
    let host: HostEndpoint

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(host.statusColor).frame(width: 7, height: 7)
            Text(host.statusDescription).font(.footnote).foregroundStyle(Theme.textSecondary).lineLimit(1)
        }
    }
}

/// Sinks a little under the finger, like a physical card.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}
