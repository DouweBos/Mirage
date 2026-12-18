// Views/Client/Stage/DisplayStageView.swift
// Mirage
//
// A connected Mac: its display floats on a glow of its own picture, under a glass island of controls that
// gets out of the way once you start working.

import MirageKit
import SwiftUI

struct DisplayStageView: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var showsKeyboard = false
    @State private var showsControls: Bool
    /// Bumped by every touch on the controls, restarting the timer that hides them.
    @State private var activity = 0

    init(host: HostEndpoint, startsImmersive: Bool = false) {
        self.host = host
        _showsControls = State(initialValue: !startsImmersive)
    }

    var body: some View {
        ZStack {
            AmbientBackdrop(channel: ambientChannel, recordsSnapshot: !client.showsAllDisplays)
            if client.showsAllDisplays {
                DisplayOverview(host: host)
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else if let display = client.selectedDisplay {
                StagePanes(primary: display, showsKeyboard: showsKeyboard)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.spring(duration: 0.45), value: client.showsAllDisplays)
        .animation(.spring(duration: 0.45), value: client.splitDisplayID)
        .overlay(alignment: .top) { controls }
        .overlay(alignment: .bottom) { notice }
        .overlay(alignment: .bottomLeading) { statsReadout }
        .environment(\.colorScheme, .dark)
        .task(id: activity) { await hideControlsLater() }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }

    /// The overview has its own thumbnails; the glow follows the display being worked on.
    private var ambientChannel: UInt8? {
        guard let id = client.selectedDisplayID ?? client.displays.first?.id else { return nil }
        return client.channel(for: id, role: client.showsAllDisplays ? .thumbnail : .main)
    }

    @ViewBuilder private var controls: some View {
        Group {
            if showsControls || client.showsAllDisplays {
                StageControls(host: host, showsKeyboard: $showsKeyboard, onHide: { setControlsVisible(false) })
                    .simultaneousGesture(TapGesture().onEnded { activity += 1 })
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                StageHandle(host: host) { setControlsVisible(true) }
                    .transition(.opacity)
            }
        }
        .padding(.top, Theme.Spacing.sm)
        .padding(.horizontal, Theme.Spacing.md)
    }

    @ViewBuilder private var notice: some View {
        if let message = client.notice {
            GlassToast(symbol: "info.circle.fill", message: message, onDismiss: client.dismissNotice)
                .padding(Theme.Spacing.lg)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: message) {
                    try? await Task.sleep(for: .seconds(6))
                    client.dismissNotice()
                }
        }
    }

    @ViewBuilder private var statsReadout: some View {
        if let stats = client.stats, !client.showsAllDisplays, client.notice == nil {
            StatsOverlay(stats: stats, isCompact: verticalSizeClass == .compact || horizontalSizeClass == .compact)
                .padding(Theme.Spacing.md)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    private func setControlsVisible(_ visible: Bool) {
        withAnimation(.spring(duration: 0.4)) { showsControls = visible }
        if visible { activity += 1 }
    }

    private func hideControlsLater() async {
        guard showsControls else { return }
        try? await Task.sleep(for: .seconds(5))
        guard !Task.isCancelled, !client.showsAllDisplays else { return }
        setControlsVisible(false)
    }
}

/// What's left of the controls while they're hidden: a small tab to bring them back.
private struct StageHandle: View {
    let host: HostEndpoint
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xs) {
                Circle().fill(Theme.success).frame(width: 6, height: 6)
                Text(host.name).font(.caption.weight(.semibold)).lineLimit(1)
                Image(systemName: "chevron.compact.down").font(.caption.weight(.bold))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 6)
            .glass(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show controls")
    }
}

#Preview {
    DisplayStageView(host: MockData.hosts[0])
        .environment(ClientViewModel.mock())
}
