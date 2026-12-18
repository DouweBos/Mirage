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

/// The app's backdrop: the background with a soft accent glow, so glass has something to refract.
struct GlowBackdrop: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.accent.opacity(0.32), .clear], center: .topLeading, startRadius: 20, endRadius: 620)
            RadialGradient(colors: [Theme.info.opacity(0.18), .clear], center: .bottomTrailing, startRadius: 20, endRadius: 700)
        }
        .ignoresSafeArea()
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
