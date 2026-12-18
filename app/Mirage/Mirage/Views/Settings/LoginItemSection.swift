// Views/Settings/LoginItemSection.swift
// Mirage

#if os(macOS)
import ServiceManagement
import SwiftUI

/// Starts Mirage Host at login, so an iPhone or iPad can reach the Mac without anyone opening the app.
struct LoginItemSection: View {
    @State private var isEnabled = SMAppService.mainApp.status == .enabled
    @State private var errorMessage: String?

    var body: some View {
        Section {
            Toggle("Open at login", isOn: Binding(get: { isEnabled }, set: setEnabled))
        } header: {
            Text("Startup")
        } footer: {
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(Theme.danger)
            }
        }
    }

    private func setEnabled(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        isEnabled = SMAppService.mainApp.status == .enabled
    }
}
#endif
