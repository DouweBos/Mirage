// DesignSystem/GlassControls.swift
// Mirage
//
// Floating controls: round glass buttons and toasts, for use over streams and backdrops.

import SwiftUI

/// The chrome of a round glass button; `GlassIconButton` and menus that look like one use it.
struct GlassIcon: View {
    let symbol: String
    var tint: Color?
    var isOn = false
    var size: CGFloat = 44
    var color: Color?

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.39, weight: .semibold))
            .foregroundStyle(color ?? (isOn ? Theme.accent : Theme.textPrimary))
            .frame(width: size, height: size)
            .contentShape(Circle())
            .glass(in: Circle(), tint: tint, interactive: true)
    }
}

struct GlassIconButton: View {
    let symbol: String
    let label: String
    var tint: Color?
    var isOn = false
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) { GlassIcon(symbol: symbol, tint: tint, isOn: isOn, size: size) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// A short message floating over the content; it doesn't move anything out of the way.
struct GlassToast: View {
    let symbol: String
    let message: String
    var tone: Banner.Tone?
    var onDismiss: (() -> Void)?

    private var color: Color {
        switch tone {
        case .caution: Theme.warning
        case .negative: Theme.danger
        case .positive: Theme.success
        case nil: Theme.accent
        }
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
            Text(message)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.textSecondary).padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
        }
        .padding(.leading, Theme.Spacing.lg)
        .padding(.trailing, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.md)
        .frame(maxWidth: 560)
        .glass(in: RoundedRectangle(cornerRadius: Theme.Radius.pill, style: .continuous))
    }
}

#Preview {
    ZStack {
        GlowBackdrop()
        VStack(spacing: Theme.Spacing.lg) {
            GlassGroup {
                HStack {
                    GlassIconButton(symbol: "keyboard", label: "Keyboard") {}
                    GlassIconButton(symbol: "square.grid.2x2", label: "All displays", isOn: true) {}
                    GlassIconButton(symbol: "xmark", label: "Disconnect", tint: Theme.danger) {}
                }
            }
            GlassToast(symbol: "moon.zzz.fill", message: "Sent a wake-up to MacBook Pro.", onDismiss: {})
            GlassToast(symbol: "exclamationmark.triangle.fill", message: "Couldn't reach Studio Mac.", tone: .negative)
        }
        .padding()
    }
}
