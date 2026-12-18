// Views/Client/DisplayStageView.swift
// Mirage
//
// A connected Mac: one display (or all of them) fills the screen, with a bar to switch.

import MirageKit
import SwiftUI

struct DisplayStageView: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        VStack(spacing: 0) {
            DisplayStageBar(host: host)
            Group {
                if client.showsAllDisplays {
                    allDisplays
                } else if let display = client.selectedDisplay {
                    DisplaySurface(display: display)
                        .padding(Theme.Spacing.lg)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background)
        // A long horizontal drag switches displays; short drags stay free for the stream's input.
        .gesture(DragGesture(minimumDistance: 80).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            if value.translation.width < 0 { client.selectNextDisplay() } else { client.selectPreviousDisplay() }
        })
    }

    private var allDisplays: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: Theme.Spacing.lg)], spacing: Theme.Spacing.lg) {
            ForEach(client.displays) { display in
                Button { client.selectDisplay(display.id) } label: { DisplaySurface(display: display) }
                    .buttonStyle(.plain)
            }
        }
        .padding(Theme.Spacing.lg)
    }
}

private struct DisplayStageBar: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Label(host.name, systemImage: "desktopcomputer")
                .font(.rowTitle)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if client.displays.count > 1 {
                Picker("Display", selection: Binding(get: { client.selectedDisplayID ?? 0 }, set: client.selectDisplay)) {
                    ForEach(client.displays) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)
                Button(action: client.toggleAllDisplays) {
                    Image(systemName: client.showsAllDisplays ? "rectangle" : "rectangle.split.2x1")
                }
                .accessibilityLabel(client.showsAllDisplays ? "Show one display" : "Show all displays")
            }
            Button("Disconnect", role: .destructive, action: client.disconnect)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(Theme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// Where a display's stream will draw; until then, its outline at the right aspect ratio.
private struct DisplaySurface: View {
    let display: DisplayInfo

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
            .fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous).strokeBorder(Theme.border))
            .overlay {
                VStack(spacing: Theme.Spacing.xs) {
                    Text(display.name).font(.cardTitle).foregroundStyle(Theme.textPrimary)
                    Text("\(display.resolutionDescription) · \(display.refreshRate) Hz")
                        .font(.monoCaption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .aspectRatio(display.aspectRatio, contentMode: .fit)
    }
}

#Preview {
    DisplayStageView(host: MockData.hosts[0])
        .environment(ClientViewModel.mock())
}
