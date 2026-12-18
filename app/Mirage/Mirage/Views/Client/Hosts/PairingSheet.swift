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
                    .background { codeField }
                    .onTapGesture { isFocused = true }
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
            .onAppear { isFocused = true }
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
            .opacity(0.02)
            .accessibilityLabel("Pairing code")
    }

    private func submit() {
        guard PairingCode(code) != nil else { return }
        Task { await client.submitPairingCode(code) }
    }
}

/// Six glass cells, in two groups of three as the Mac shows them.
private struct CodeCells: View {
    let code: String
    let isFocused: Bool
    let hasError: Bool

    var body: some View {
        GlassGroup(spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                ForEach(0 ..< 6, id: \.self) { index in
                    if index == 3 { Spacer().frame(width: Theme.Spacing.sm) }
                    cell(index)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func cell(_ index: Int) -> some View {
        let digits = Array(code)
        let isCurrent = isFocused && index == min(digits.count, 5)
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return Text(index < digits.count ? String(digits[index]) : "")
            .font(.pairingCode)
            .foregroundStyle(Theme.textPrimary)
            .frame(width: 48, height: 60)
            .glass(in: shape)
            .overlay {
                shape.strokeBorder(hasError ? Theme.danger : Theme.accent, lineWidth: 2)
                    .opacity(hasError || isCurrent ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.15), value: code)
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
