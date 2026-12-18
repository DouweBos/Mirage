// Views/Host/HostCards.swift
// Mirage
//
// The host menu's state cards: a pending pairing, the connected device and missing permissions.

import MirageKit
import SwiftUI

struct PairingCodeCard: View {
    let request: PairingRequest
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Pair with \(request.deviceName)").font(.sectionLabel).foregroundStyle(Theme.textSecondary)
            Text(request.code.description)
                .font(.pairingCode)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("pairingCode")
            HStack {
                Text("Enter this code on \(request.deviceName).")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button("Cancel", action: cancel).controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: Theme.Spacing.md)
    }
}

struct ConnectedClientCard: View {
    let client: ConnectedClient
    let disconnect: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: "ipad.landscape.and.iphone")
                .font(.title3)
                .foregroundStyle(Theme.success)
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                Text(client.streamCount == 1 ? "Watching 1 display" : "Watching \(client.streamCount) displays")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button("Disconnect", action: disconnect).controlSize(.small)
        }
        .card(padding: Theme.Spacing.md)
    }
}

struct PermissionsCard: View {
    @Environment(HostViewModel.self) private var host

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Permissions").font(.sectionLabel).foregroundStyle(Theme.textSecondary)
            if !host.permissions.canCaptureScreen {
                row("Screen Recording", detail: "To show this Mac's displays", action: host.requestScreenCapture)
            }
            if !host.permissions.canControlInput {
                row("Accessibility", detail: "To use the keyboard, mouse and touch", action: host.requestInputControl)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: Theme.Spacing.md)
    }

    private func row(_ title: String, detail: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button("Allow…", action: action).controlSize(.small)
        }
    }
}

#Preview {
    VStack {
        PairingCodeCard(request: MockData.pairingRequest) {}
        ConnectedClientCard(client: ConnectedClient(id: "1", name: "iPad Pro", streamCount: 1)) {}
        PermissionsCard()
    }
    .padding()
    .frame(width: 320)
    .background(Theme.background)
    .environment(HostViewModel.mock())
}
