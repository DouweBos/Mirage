// Views/Client/Stage/StageControls.swift
// Mirage
//
// The floating glass island over a stream: which Mac, which display, and the session's options.

import MirageKit
import SwiftUI
import UniformTypeIdentifiers

struct StageControls: View {
    let host: HostEndpoint
    @Binding var showsKeyboard: Bool
    let onHide: () -> Void
    @Environment(ClientViewModel.self) private var client
    @Namespace private var selection
    @State private var picksFile = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private var isCompact: Bool { false }
    #endif

    var body: some View {
        GlassGroup(spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                hostChip
                if !isCompact, client.displays.count > 1 { displaySwitcher }
                if client.displays.count > 1, !client.showsAllDisplays {
                    GlassIconButton(symbol: client.splitAxis == .sideBySide ? "rectangle.split.2x1" : "rectangle.split.1x2",
                                    label: client.splitDisplay == nil ? "Show two displays" : "Show one display",
                                    isOn: client.splitDisplay != nil, action: client.toggleSplit)
                }
                if client.displays.count > 1 {
                    GlassIconButton(symbol: "square.grid.2x2", label: client.showsAllDisplays ? "Show one display" : "Show all displays",
                                    isOn: client.showsAllDisplays, action: client.toggleAllDisplays)
                }
                if !client.showsAllDisplays {
                    GlassIconButton(symbol: showsKeyboard ? "keyboard.chevron.compact.down" : "keyboard",
                                    label: showsKeyboard ? "Hide keyboard" : "Show keyboard", isOn: showsKeyboard) {
                        showsKeyboard.toggle()
                    }
                }
                optionsMenu
                GlassIconButton(symbol: "xmark", label: "Disconnect", action: client.disconnect)
            }
        }
    }

    private var hostChip: some View {
        Button(action: onHide) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: host.symbolName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(host.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if !isCompact, let detail { Text(detail).font(.monoCaption).foregroundStyle(Theme.textSecondary).lineLimit(1) }
                }
                Circle().fill(Theme.success).frame(width: 7, height: 7)
                if !client.showsAllDisplays {
                    Image(systemName: "chevron.compact.up").font(.caption.weight(.bold)).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .frame(height: 44)
            .glass(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(host.name), hide controls")
    }

    private var detail: String? {
        if client.showsAllDisplays { return "\(client.displays.count) displays" }
        guard let display = client.selectedDisplay else { return nil }
        return "\(display.resolutionDescription) · \(display.refreshRate) Hz"
    }

    /// The display being shown carries its name on an accent pill; the others are icons, to keep the island short.
    private var displaySwitcher: some View {
        HStack(spacing: 2) {
            ForEach(client.displays) { display in
                let isSelected = !client.showsAllDisplays && display.id == client.activeDisplayID
                let isShown = !client.showsAllDisplays && (display.id == client.selectedDisplayID || display.id == client.splitDisplay?.id)
                Button { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { client.pickDisplay(display.id) } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: display.symbolName).font(.system(size: 15, weight: .semibold))
                        if isSelected {
                            Text(display.name).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                        }
                    }
                    .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
                    .padding(.horizontal, isSelected ? Theme.Spacing.md : 11)
                    .frame(minWidth: 36)
                    .frame(height: 36)
                    .background {
                        if isSelected {
                            Capsule().fill(Theme.accent).matchedGeometryEffect(id: "selection", in: selection)
                        } else if isShown {
                            Capsule().fill(Theme.selectionFill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(display.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .glass()
    }

    private var optionsMenu: some View {
        Menu {
            if isCompact, client.displays.count > 1 {
                Picker("Display", selection: Binding(get: { client.activeDisplayID ?? 0 }, set: client.pickDisplay)) {
                    ForEach(client.displays) { Label($0.name, systemImage: $0.symbolName).tag($0.id) }
                }
                Divider()
            }
            if client.displays.count > 1 {
                Picker("Two Displays", selection: Binding(get: { client.splitAxis }, set: client.setSplitAxis)) {
                    Label("Side by Side", systemImage: "rectangle.split.2x1").tag(SplitAxis.sideBySide)
                    Label("Top and Bottom", systemImage: "rectangle.split.1x2").tag(SplitAxis.stacked)
                }
                Divider()
            }
            Toggle(isOn: Binding(get: { client.zoomsToFill }, set: client.setZoomsToFill)) {
                Label("Zoom to Fill", systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Toggle(isOn: Binding(get: { client.usesTouchMode }, set: client.setUsesTouchMode)) {
                Label("Touch Mode", systemImage: "hand.point.up.left")
            }
            Toggle(isOn: Binding(get: { client.streamsAudio }, set: client.setStreamsAudio)) {
                Label("Play Mac Sound", systemImage: "speaker.wave.2")
            }
            Toggle(isOn: Binding(get: { client.hidesMacScreen }, set: client.setHidesMacScreen)) {
                Label("Hide Mac's Screen", systemImage: "eye.slash")
            }
            Toggle(isOn: Binding(get: { client.matchesDeviceResolution }, set: client.setMatchesDeviceResolution)) {
                Label("Extra Display at This Resolution", systemImage: "rectangle.on.rectangle")
            }
            Button { client.moveFocusedWindowHere() } label: {
                Label("Move Window Here", systemImage: "macwindow")
            }
            Toggle(isOn: Binding(get: { client.followsFocus }, set: client.setFollowsFocus)) {
                Label("Follow Focused Window", systemImage: "macwindow.on.rectangle")
            }
            Toggle(isOn: Binding(get: { client.showsStats }, set: client.setShowsStats)) {
                Label("Show Stream Stats", systemImage: "chart.bar.xaxis")
            }
            Divider()
            Button { picksFile = true } label: {
                Label("Send File to Mac…", systemImage: "square.and.arrow.up.on.square")
            }
        } label: {
            GlassIcon(symbol: "slider.horizontal.3")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Options")
        .fileImporter(isPresented: $picksFile, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result else { return }
            client.sendFiles(urls.compactMap { try? OutgoingFile.copy($0) })
        }
    }
}

extension DisplayInfo {
    var symbolName: String {
        if isVirtual { return "rectangle.dashed" }
        return isMain ? "menubar.rectangle" : "display"
    }
}
