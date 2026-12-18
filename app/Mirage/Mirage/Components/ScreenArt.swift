// Components/ScreenArt.swift
// Mirage

import MirageKit
import SwiftUI

/// A Mac's screen as it was last seen, or an illustration of one until there's been a session.
/// Asleep Macs fade to grey, the way a screen goes dark.
struct ScreenArt: View {
    let host: HostEndpoint
    let image: CGImage?
    var cornerRadius: CGFloat = Theme.Radius.card
    /// Dims the screen and drops the placeholder's symbol, to make room for a spinner on top.
    var isBusy = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [Theme.glowPrimary, Theme.glowSecondary, Theme.glowTertiary],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if !isBusy {
                    Image(systemName: host.symbolName)
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(Theme.onAccent.opacity(0.9))
                }
            }
            if isBusy { Theme.background.opacity(0.25) }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .saturation(host.isOnline ? 1 : (image == nil ? 0.4 : 0))
        .brightness(host.isOnline ? 0 : -0.15)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Theme.textPrimary.opacity(0.1), lineWidth: 1) }
        .overlay(alignment: .topTrailing) {
            if !host.isOnline {
                Image(systemName: "moon.zzz.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 34, height: 34)
                    .glass(in: Circle())
                    .padding(Theme.Spacing.sm)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack {
        ScreenArt(host: MockData.hosts[0], image: nil)
        ScreenArt(host: HostEndpoint(id: "x", name: "Mac mini", isPaired: true), image: nil)
    }
    .padding()
    .background(GlowBackdrop())
}
