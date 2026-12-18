// Updates/UpdateCommands.swift
// Mirage

#if os(macOS)
import SwiftUI

/// Mirage Host > Check for Updates…, under About; the menu bar window has the same button.
struct UpdateCommands: Commands {
    let updater: AppUpdater

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates\u{2026}") { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
    }
}
#endif
