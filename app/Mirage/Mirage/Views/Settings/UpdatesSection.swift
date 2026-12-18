// Views/Settings/UpdatesSection.swift
// Mirage

#if os(macOS)
import SwiftUI

/// Sparkle's beta channel and a manual check; Mac only, the iPhone and iPad app updates through TestFlight.
struct UpdatesSection: View {
    @AppStorage(MiragePreferences.Key.receivesBetaUpdates) private var receivesBetaUpdates = false
    @Environment(AppUpdater.self) private var updater

    var body: some View {
        Section {
            Toggle("Receive beta updates", isOn: $receivesBetaUpdates)
            Button("Check for Updates\u{2026}") { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        } header: {
            Text("Updates")
        } footer: {
            Text(AppUpdater.isEnabled ? "Mirage Host checks for updates daily." : "Development builds don't update.")
                .font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}
#endif
