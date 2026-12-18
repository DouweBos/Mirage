// Views/Client/PairingSheet.swift
// Mirage

import MirageKit
import SwiftUI

/// First connection to a Mac: the code it shows proves the device is in the same room.
struct PairingSheet: View {
    let host: HostEndpoint
    @Environment(ClientViewModel.self) private var client
    @State private var code = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.lg) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.accent)
                Text("Enter the code \(host.name) shows in Mirage Host's menu or notification.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.textSecondary)
                TextField("123 456", text: $code)
                    .font(.pairingCode)
                    .multilineTextAlignment(.center)
                    .focused($isFocused)
                #if os(iOS)
                    .keyboardType(.numberPad)
                #endif
                    .onSubmit(submit)
                if let message = client.errorMessage {
                    Text(message).font(.callout).foregroundStyle(Theme.danger)
                }
                Button("Pair", action: submit)
                    .buttonStyle(.borderedProminent)
                    .disabled(PairingCode(code) == nil)
            }
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: 420)
            .navigationTitle("Pair with \(host.name)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: client.cancelPairing) }
            }
            .onAppear { isFocused = true }
        }
    }

    private func submit() {
        Task { await client.submitPairingCode(code) }
    }
}

#Preview {
    PairingSheet(host: MockData.hosts[0])
        .environment(ClientViewModel.mock())
}
