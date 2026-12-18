// DesignSystem/CardSurface.swift
// Mirage
//
// The cards content sits in: padded, or edge to edge for lists.

import SwiftUI

private struct CardSurface: ViewModifier {
    let padding: CGFloat?

    func body(content: Content) -> some View {
        content
            .padding(padding ?? 0)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.5))
    }
}

extension View {
    func card(padding: CGFloat = Theme.Spacing.lg) -> some View {
        modifier(CardSurface(padding: padding))
    }

    /// A card without padding, for scrolling content that runs to its edges.
    func panel() -> some View {
        modifier(CardSurface(padding: nil))
    }
}

#Preview {
    VStack {
        Text("Card").card()
        Text("Panel").frame(width: 200, height: 80).panel()
    }
    .padding()
    .background(Theme.background)
}
