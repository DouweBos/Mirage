// Views/Client/Hosts/SearchingCard.swift
// Mirage
//
// The start screen before any Mac has answered.

import SwiftUI

/// While no Mac has answered yet: listens, and walks a first-time user through setting up the Mac.
struct SearchingCard: View {
    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            RadarPulse()
            Text("Looking for your Mac…").font(.heroTitle).foregroundStyle(Theme.textPrimary)
            Text("Your Mac shows up here by itself once it's ready.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                SetupStep(number: 1, symbol: "arrow.down.app", title: "Install Mirage Host",
                          detail: "The free companion app for your Mac.")
                SetupStep(number: 2, symbol: "menubar.rectangle", title: "Open it on your Mac",
                          detail: "It lives in the menu bar and starts sharing right away.")
                SetupStep(number: 3, symbol: "wifi", title: "Join the same network",
                          detail: "Keep your Mac and this device on one Wi-Fi.")
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.top, Theme.Spacing.sm)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: 460)
        .glassCard()
    }
}

/// One numbered step of setting up a Mac.
private struct SetupStep: View {
    let number: Int
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
                .glass(in: Circle(), tint: Theme.accent.opacity(0.12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(.footnote).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(title). \(detail)")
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
        .frame(width: 160, height: 160)
        .accessibilityHidden(true)
    }
}

#Preview {
    SearchingCard()
        .padding()
        .background(GlowBackdrop())
}
