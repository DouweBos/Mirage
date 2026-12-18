// Views/Client/Stage/StagePanes.swift
// Mirage
//
// The live displays on the stage: one, or two in a split, each a pane you can work in directly.

import MirageKit
import SwiftUI

struct StagePanes: View {
    let primary: DisplayInfo
    let showsKeyboard: Bool
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        if let secondary = client.splitDisplay {
            let layout = client.splitAxis == .sideBySide
                ? AnyLayout(HStackLayout(spacing: Theme.Spacing.md)) : AnyLayout(VStackLayout(spacing: Theme.Spacing.md))
            layout {
                pane(primary, isSplit: true)
                pane(secondary, isSplit: true)
            }
            .padding(Theme.Spacing.md)
            .animation(.spring(duration: 0.45), value: client.splitAxis)
        } else {
            pane(primary, isSplit: false)
        }
    }

    private func pane(_ display: DisplayInfo, isSplit: Bool) -> some View {
        let isFocused = !isSplit || client.activeDisplayID == display.id
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        // The pane's size comes from the space it's given, never from the stream inside it.
        return Color.clear
            .overlay {
                StreamSurface(display: display, role: .main, isInteractive: true, showsKeyboard: showsKeyboard, isFocused: isFocused,
                              fillsSpace: true)
                    .clipShape(shape)
                    .overlay {
                        if isSplit {
                            shape.strokeBorder(isFocused ? Theme.accent : Theme.textPrimary.opacity(0.12), lineWidth: isFocused ? 2.5 : 1)
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if isSplit { PaneLabel(display: display, isFocused: isFocused).padding(Theme.Spacing.sm) }
                    }
                    .shadow(color: Theme.background.opacity(0.7), radius: 30, y: 10)
                    .modifier(PrimaryHero(isPrimary: display.id == primary.id, hostID: client.connectedHost?.id))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.2), value: isFocused)
            .id(display.id)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}

/// The main pane continues the Mac's screen from its card and the connecting screen.
private struct PrimaryHero: ViewModifier {
    let isPrimary: Bool
    let hostID: String?

    func body(content: Content) -> some View {
        if isPrimary, let hostID {
            content.hero(HostEndpoint.screenHeroID(hostID))
        } else {
            content
        }
    }
}

/// Which display a pane is, small enough to stay out of the way.
private struct PaneLabel: View {
    let display: DisplayInfo
    let isFocused: Bool

    var body: some View {
        Label(display.name, systemImage: display.symbolName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(isFocused ? Theme.accent : Theme.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, Theme.Spacing.sm)
            .padding(.vertical, 5)
            .glass()
            .allowsHitTesting(false)
    }
}
