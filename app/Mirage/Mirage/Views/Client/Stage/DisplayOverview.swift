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
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    /// A phone held upright: one display per row. Held sideways it has the width for two.
    private var isNarrow: Bool { widthClass == .compact && heightClass == .regular }
    #else
    private var isNarrow: Bool { false }
    #endif

    /// Fixed columns rather than adaptive ones, so two displays sit centered instead of hugging the left edge.
    private var columns: [GridItem] {
        let count = isNarrow ? 1 : min(max(client.displays.count, 1), 3)
        return Array(repeating: GridItem(.flexible(maximum: 560), spacing: Theme.Spacing.xl, alignment: .top), count: count)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: Theme.Spacing.xl) {
                    VStack(spacing: Theme.Spacing.xs) {
                        Text(host.name).font(.heroTitle).foregroundStyle(Theme.textPrimary)
                        Text("\(client.displays.count) displays · tap one to work on it")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    LazyVGrid(columns: columns, spacing: Theme.Spacing.xl) {
                        ForEach(client.displays) { display in
                            DisplayTile(display: display, isSelected: display.id == client.selectedDisplayID) {
                                client.selectDisplay(display.id)
                            }
                        }
                    }
                    .frame(maxWidth: 1100)
                }
                .padding(.horizontal, Theme.Spacing.xl)
                // Clears the floating controls.
                .padding(.vertical, 76)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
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
                    Text(display.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(display.resolutionDescription).font(.monoCaption).foregroundStyle(Theme.textSecondary)
                }
                .lineLimit(1)
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, 6)
                .glass()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityLabel(display.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
