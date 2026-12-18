// DesignSystem/HeroTransition.swift
// Mirage
//
// One element that moves between screens, e.g. a Mac's screen growing from its card into the stream.

import SwiftUI

extension EnvironmentValues {
    /// Set once at the root, so views on different screens can share a matched geometry.
    @Entry var heroNamespace: Namespace.ID?
}

extension View {
    /// Marks this view as `id`'s hero: when one screen replaces another, views with the same id morph into each other.
    func hero(_ id: String) -> some View {
        modifier(HeroModifier(id: id))
    }
}

private struct HeroModifier: ViewModifier {
    let id: String
    @Environment(\.heroNamespace) private var namespace

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedGeometryEffect(id: id, in: namespace, properties: .frame)
        } else {
            content
        }
    }
}
