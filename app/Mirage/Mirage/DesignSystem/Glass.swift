// DesignSystem/Glass.swift
// Mirage
//
// Liquid Glass where the OS has it (iOS and macOS 26), a material that reads the same way before that.
// Everything floating over a stream or a backdrop uses these instead of opaque surfaces.

import SwiftUI

extension View {
    /// A glass surface in `shape`; `tint` colors it, `interactive` makes it react to touch like a control.
    @ViewBuilder
    func glass(in shape: some Shape = Capsule(), tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(Self.glassStyle(tint: tint, interactive: interactive), in: shape)
        } else {
            background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint { shape.fill(tint.opacity(0.35)) }
                    shape.stroke(Theme.textPrimary.opacity(0.12), lineWidth: 0.5)
                }
            }
        }
    }

    @available(iOS 26, macOS 26, *)
    private static func glassStyle(tint: Color?, interactive: Bool) -> Glass {
        var style = Glass.regular
        if let tint { style = style.tint(tint) }
        if interactive { style = style.interactive() }
        return style
    }

    /// A glass card: the floating counterpart of `.card()`.
    func glassCard(padding: CGFloat = Theme.Spacing.lg, cornerRadius: CGFloat = Theme.Radius.glass) -> some View {
        self.padding(padding).glass(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Glass button chrome; `prominent` fills it with the accent for the primary action.
    @ViewBuilder
    func glassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26, macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

/// Lets neighbouring glass shapes blend and morph into each other, as the system's own controls do.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = Theme.Spacing.sm
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// The app's backdrop: a soft gradient of the glow tokens that drifts slowly, so glass has something to refract.
struct GlowBackdrop: View {
    /// Off behind a stream, where nothing should move but the Mac.
    var isAnimated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isAnimated, !reduceMotion {
                TimelineView(.animation(minimumInterval: 1 / 20)) { context in
                    GlowGradient(phase: context.date.timeIntervalSinceReferenceDate / 9)
                }
            } else {
                GlowGradient(phase: 0)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct GlowGradient: View {
    let phase: Double

    var body: some View {
        if #available(iOS 18, macOS 15, *) {
            let drift = Float(sin(phase)) * 0.12
            let sway = Float(cos(phase * 0.8)) * 0.1
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.5 + drift, 0.45 + sway], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1]
            ], colors: [
                Theme.glowPrimary, Theme.glowPrimary.mix(with: Theme.background, by: 0.5), Theme.glowTertiary,
                Theme.background, Theme.background, Theme.glowSecondary.mix(with: Theme.background, by: 0.35),
                Theme.glowTertiary.mix(with: Theme.background, by: 0.4), Theme.background, Theme.glowSecondary
            ])
        } else {
            ZStack {
                Theme.background
                RadialGradient(colors: [Theme.glowPrimary, .clear], center: .topLeading, startRadius: 20, endRadius: 640)
                RadialGradient(colors: [Theme.glowSecondary, .clear], center: .bottomTrailing, startRadius: 20, endRadius: 700)
            }
        }
    }
}

#Preview {
    ZStack {
        GlowBackdrop()
        VStack(spacing: Theme.Spacing.lg) {
            GlassGroup {
                HStack {
                    Label("Studio Mac", systemImage: "desktopcomputer").padding(.horizontal).padding(.vertical, 10).glass()
                    Image(systemName: "keyboard").padding(12).glass(in: Circle(), interactive: true)
                }
            }
            Text("A glass card").glassCard()
            Button("Connect") {}.glassButtonStyle(prominent: true)
        }
    }
}
