// Gallery/Stories/ComponentStories.swift
// Mirage
//
// The design system and Mirage's components on their own, cropped to their height.

#if DEBUG && os(iOS)
import MirageKit
import SwiftUI

enum ComponentStories {
    static var all: [GalleryStory] {
        [
            GalleryStory("design/theme", screen: false) { ThemeSheet() },
            GalleryStory("components/toasts", screen: false) {
                VStack(spacing: Theme.Spacing.md) {
                    GlassToast(symbol: "exclamationmark.triangle.fill", message: "Couldn't reach Studio Mac.", tone: .negative,
                               onDismiss: {})
                    GlassToast(symbol: "info.circle.fill", message: "Sent a wake-up to MacBook Pro.", onDismiss: {})
                    GlassToast(symbol: "checkmark.circle.fill", message: "Paired with Studio Mac.", tone: .positive)
                }
                .padding(Theme.Spacing.lg)
                .background(GlowBackdrop())
            },
            GalleryStory("components/glass-controls", screen: false) {
                GlassGroup {
                    HStack(spacing: Theme.Spacing.sm) {
                        GlassIconButton(symbol: "square.grid.2x2", label: "All displays", isOn: true) {}
                        GlassIconButton(symbol: "keyboard", label: "Keyboard") {}
                        GlassIconButton(symbol: "slider.horizontal.3", label: "Options") {}
                        GlassIconButton(symbol: "xmark", label: "Disconnect", tint: Theme.danger.opacity(0.55)) {}
                    }
                }
                .padding(Theme.Spacing.xl)
                .frame(maxWidth: .infinity)
                .background(GlowBackdrop())
            },
            GalleryStory("components/host-badges", screen: false) {
                HStack(spacing: Theme.Spacing.xl) {
                    ForEach(MockData.hosts) { HostBadge(host: $0) }
                    HostBadge(host: HostEndpoint(id: "off", name: "Mac mini", isPaired: true, macAddresses: ["aa:bb"]))
                }
                .padding(Theme.Spacing.xl)
                .frame(maxWidth: .infinity)
                .background(GlowBackdrop())
            },
            GalleryStory("components/display-rows", screen: false) {
                VStack(spacing: 0) {
                    DisplayRow(display: MockData.displays[0], isSelected: true)
                    DisplayRow(display: MockData.displays[1])
                    DisplayRow(display: DisplayInfo(id: 9, name: "Mirage – iPad Pro", pixelWidth: 2732, pixelHeight: 2048,
                                                    refreshRate: 120, isVirtual: true))
                }
                .card()
            },
            GalleryStory("components/key-bar", screen: false) {
                VStack(spacing: Theme.Spacing.md) {
                    KeyBar(state: KeyBarState()) { _ in }
                    KeyBar(state: {
                        let state = KeyBarState()
                        state.latched = [.control, .command]
                        return state
                    }()) { _ in }
                }
                .frame(maxWidth: 430)
                .padding(Theme.Spacing.lg)
                .frame(maxWidth: .infinity)
                .background(Theme.background)
            },
            GalleryStory("components/display-placeholder", screen: false) {
                DisplayPlaceholder(display: MockData.displays[0], isWaiting: true)
                    .frame(height: 240)
                    .padding(Theme.Spacing.lg)
                    .frame(maxWidth: .infinity)
                    .background(GlowBackdrop())
                    .environment(\.colorScheme, .dark)
            }
        ]
    }
}

/// Every color token and type style, to judge a palette change at a glance.
private struct ThemeSheet: View {
    private let colors: [(String, Color)] = [
        ("background", Theme.background), ("surface", Theme.surface), ("surfaceRaised", Theme.surfaceRaised),
        ("border", Theme.border), ("textPrimary", Theme.textPrimary), ("textSecondary", Theme.textSecondary),
        ("accent", Theme.accent), ("success", Theme.success), ("warning", Theme.warning), ("danger", Theme.danger),
        ("info", Theme.info), ("selectionFill", Theme.selectionFill), ("subtleFill", Theme.subtleFill)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: Theme.Spacing.sm)], spacing: Theme.Spacing.sm) {
                ForEach(colors, id: \.0) { name, color in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        RoundedRectangle(cornerRadius: Theme.Radius.tile)
                            .fill(color)
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile).strokeBorder(Theme.border))
                            .frame(height: 44)
                        Text(name).font(.monoCaption).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                Text("Page title").font(.pageTitle)
                Text("Card title").font(.cardTitle)
                Text("Row title").font(.rowTitle)
                Text("SECTION LABEL").font(.sectionLabel).foregroundStyle(Theme.textSecondary)
                Text("3024 × 1964 · 120 Hz").font(.monoCaption).foregroundStyle(Theme.textSecondary)
                Text("123 456").font(.pairingCode)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
#endif
