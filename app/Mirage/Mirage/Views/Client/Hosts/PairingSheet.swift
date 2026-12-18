// Views/Client/Hosts/PairingSheet.swift
// Mirage

import MirageKit
import SwiftUI

/// First connection to a Mac: the code it shows proves the device is in the same room.
struct PairingSheet: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client
    @State private var code = ""
    @FocusState private var isFocused: Bool
    /// Bumped by each rejected code: shakes the cells and buzzes.
    @State private var rejections = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.xl) {
                HostBadge(host: host, size: 76)
                VStack(spacing: Theme.Spacing.sm) {
                    Text("Pair with \(host.name)").font(.pageTitle).foregroundStyle(Theme.textPrimary)
                    Text("Enter the code it shows in Mirage Host's menu or notification.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.textSecondary)
                }
                CodeCells(code: code, isFocused: isFocused, hasError: client.errorMessage != nil)
                    .modifier(Shake(amount: CGFloat(rejections)))
                    // On top, so a tap or click lands on the field itself and a hardware keyboard types into it.
                    .overlay { codeField }
                if let message = client.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                }
                Button(action: submit) { Text("Pair").font(.headline).frame(maxWidth: 220).padding(.vertical, 4) }
                    .glassButtonStyle(prominent: true)
                    .disabled(PairingCode(code) == nil)
            }
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GlowBackdrop())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: client.cancelPairing) }
            }
            // Focusing while the sheet is still sliding in doesn't stick.
            .task {
                try? await Task.sleep(for: .milliseconds(450))
                isFocused = true
            }
            .onChange(of: client.errorMessage) { _, message in
                guard message != nil else { return }
                code = ""
                withAnimation(.linear(duration: 0.45)) { rejections += 1 }
            }
            .sensoryFeedback(.error, trigger: rejections)
        }
    }

    /// Takes the typing behind the cells, so the cells can draw the digits their own way.
    private var codeField: some View {
        TextField("", text: Binding(get: { code }, set: { code = String($0.filter(\.isNumber).prefix(6)) }))
            .focused($isFocused)
        #if os(iOS)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
        #endif
            .onSubmit(submit)
            // Invisible but live: the cells draw the digits and the caret.
            .foregroundStyle(Color.clear)
            .tint(Color.clear)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .accessibilityLabel("Pairing code")
    }

    private func submit() {
        guard PairingCode(code) != nil else { return }
        Task { await client.submitPairingCode(code) }
    }
}

/// Side to side a few times, like a password field refusing a password.
private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(amount * .pi * 6), y: 0))
    }
}

#Preview {
    PairingSheet(host: MockData.hosts[0])
        .environment(ClientViewModel.mock())
}
