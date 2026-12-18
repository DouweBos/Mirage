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
        VStack(spacing: Theme.Spacing.md) {
            VStack(spacing: 2) {
                Text("Pairing with \(request.deviceName)").font(.cardTitle).foregroundStyle(Theme.textPrimary)
                Text("Enter this code on \(request.deviceName).").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            CodeCells(code: request.code.description.filter(\.isNumber), cellWidth: 38)
                .accessibilityElement()
                .accessibilityLabel(request.code.description)
                .accessibilityIdentifier("pairingCode")
            Button("Cancel", action: cancel)
                .font(.caption.weight(.medium))
                .glassButtonStyle()
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: Theme.Spacing.md, cornerRadius: 20)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1.5)
        }
    }
}

struct ConnectedClientCard: View {
    let client: ConnectedClient
    let disconnect: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            GlassIcon(symbol: "ipad.landscape.and.iphone", tint: Theme.success.opacity(0.18), size: 40, color: Theme.success)
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                Text(client.streamCount == 1 ? "Watching 1 display" : "Watching \(client.streamCount) displays")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button("Disconnect", action: disconnect)
                .font(.caption.weight(.medium))
                .glassButtonStyle()
                .controlSize(.small)
        }
        .glassCard(padding: Theme.Spacing.md, cornerRadius: 20)
    }
}

struct PermissionsCard: View {
    @Environment(HostViewModel.self) private var host

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Needs your OK").font(.sectionLabel).foregroundStyle(Theme.textSecondary)
            if !host.permissions.canCaptureScreen {
                row("Screen Recording", symbol: "rectangle.dashed.badge.record", detail: "To show this Mac's displays",
                    action: host.requestScreenCapture)
            }
            if !host.permissions.canControlInput {
                row("Accessibility", symbol: "hand.point.up.left", detail: "To use the keyboard, mouse and touch",
                    action: host.requestInputControl)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: Theme.Spacing.md, cornerRadius: 20)
    }

    private func row(_ title: String, symbol: String, detail: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: Theme.Spacing.md) {
            GlassIcon(symbol: symbol, tint: Theme.warning.opacity(0.18), size: 34, color: Theme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button("Allow", action: action)
                .font(.caption.weight(.semibold))
                .glassButtonStyle(prominent: true)
                .controlSize(.small)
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
    .frame(width: 340)
    .background(GlowBackdrop(isAnimated: false))
    .environment(HostViewModel.mock())
}
