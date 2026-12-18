// Views/Client/Stage/DisplayOverview.swift
// Mirage
//
// Every display of the Mac side by side, live, Mission Control style; tap one to work on it.

import MirageKit
import SwiftUI

struct DisplayOverview: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private var isCompact: Bool { false }
    #endif

    /// Fixed columns rather than adaptive ones, so two displays sit centered instead of hugging the left edge.
    private var columns: [GridItem] {
        let count = isCompact ? 1 : min(max(client.displays.count, 1), 3)
        return Array(repeating: GridItem(.flexible(maximum: 560), spacing: Theme.Spacing.xl, alignment: .top), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                VStack(spacing: Theme.Spacing.xs) {
                    Text(host.name).font(.pageTitle).foregroundStyle(Theme.textPrimary)
                    Text("Choose a display").font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                LazyVGrid(columns: columns, spacing: Theme.Spacing.xl) {
                    ForEach(client.displays) { display in
                        DisplayTile(display: display, isSelected: display.id == client.selectedDisplayID) {
                            client.selectDisplay(display.id)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.xl)
            // Clears the floating controls.
            .padding(.top, 76)
            .padding(.bottom, Theme.Spacing.xl)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct DisplayTile: View {
    let display: DisplayInfo
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.md) {
                StreamSurface(display: display, role: .thumbnail)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                            .strokeBorder(isSelected ? Theme.accent : Theme.textPrimary.opacity(0.14), lineWidth: isSelected ? 3 : 1)
                    }
                    .shadow(color: Theme.background.opacity(0.7), radius: 24, y: 12)
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: display.symbolName).foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                    Text(display.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(display.resolutionDescription).font(.monoCaption).foregroundStyle(Theme.textSecondary)
                }
                .lineLimit(1)
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, Theme.Spacing.sm)
                .glass()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityLabel(display.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
