// Views/Client/DisplayStageView.swift
// Mirage
//
// A connected Mac: one display (or all of them) fills the screen, with a bar to switch and set options.

import MirageKit
import SwiftUI

struct DisplayStageView: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client
    @State private var showsKeyboard = false

    var body: some View {
        VStack(spacing: 0) {
            DisplayStageBar(host: host, showsKeyboard: $showsKeyboard)
            Group {
                if client.showsAllDisplays {
                    allDisplays
                } else if let display = client.selectedDisplay {
                    StreamSurface(display: display, role: .main, isInteractive: true, showsKeyboard: showsKeyboard)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { noticeBanner }
        }
        .background(Theme.background)
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }

    private var allDisplays: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: Theme.Spacing.lg)], spacing: Theme.Spacing.lg) {
                ForEach(client.displays) { display in
                    Button { client.selectDisplay(display.id) } label: {
                        VStack(spacing: Theme.Spacing.xs) {
                            StreamSurface(display: display, role: .thumbnail)
                                .allowsHitTesting(false)
                            Text(display.name).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Theme.Spacing.lg)
        }
    }

    @ViewBuilder private var noticeBanner: some View {
        if let notice = client.notice {
            Banner(symbol: "info.circle.fill", message: notice, onDismiss: client.dismissNotice)
                .frame(maxWidth: 520)
                .padding(Theme.Spacing.md)
                .task(id: notice) {
                    try? await Task.sleep(for: .seconds(6))
                    client.dismissNotice()
                }
        }
    }
}

private struct DisplayStageBar: View {
    let host: HostEndpoint
    @Binding var showsKeyboard: Bool
    @Environment(ClientViewModel.self) private var client
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private var isCompact: Bool { false }
    #endif

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Label(host.name, systemImage: "desktopcomputer")
                .font(.rowTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer()
            if client.displays.count > 1 {
                displayPicker
                Button(action: client.toggleAllDisplays) {
                    Image(systemName: client.showsAllDisplays ? "rectangle" : "rectangle.split.2x1")
                }
                .accessibilityLabel(client.showsAllDisplays ? "Show one display" : "Show all displays")
            }
            Button { showsKeyboard.toggle() } label: {
                Image(systemName: showsKeyboard ? "keyboard.chevron.compact.down" : "keyboard")
            }
            .accessibilityLabel(showsKeyboard ? "Hide keyboard" : "Show keyboard")
            optionsMenu
            Button(role: .destructive, action: client.disconnect) {
                if isCompact { Image(systemName: "xmark.circle") } else { Text("Disconnect") }
            }
            .accessibilityLabel("Disconnect")
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(Theme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var optionsMenu: some View {
        Menu {
            Toggle(isOn: Binding(get: { client.usesTouchMode }, set: client.setUsesTouchMode)) {
                Label("Touch Mode", systemImage: "hand.point.up.left")
            }
            Toggle(isOn: Binding(get: { client.streamsAudio }, set: client.setStreamsAudio)) {
                Label("Play Mac Sound", systemImage: "speaker.wave.2")
            }
            Toggle(isOn: Binding(get: { client.matchesDeviceResolution }, set: client.setMatchesDeviceResolution)) {
                Label("Extra Display at This Resolution", systemImage: "rectangle.on.rectangle")
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .accessibilityLabel("Options")
    }

    // A segmented control doesn't fit an iPhone's width; a menu does.
    @ViewBuilder private var displayPicker: some View {
        let picker = Picker("Display", selection: Binding(get: { client.selectedDisplayID ?? 0 }, set: client.selectDisplay)) {
            ForEach(client.displays) { Text($0.name).tag($0.id) }
        }
        if isCompact {
            picker.pickerStyle(.menu).lineLimit(1).fixedSize()
        } else {
            picker.pickerStyle(.segmented).frame(maxWidth: 360)
        }
    }
}

#Preview {
    DisplayStageView(host: MockData.hosts[0])
        .environment(ClientViewModel.mock())
}
