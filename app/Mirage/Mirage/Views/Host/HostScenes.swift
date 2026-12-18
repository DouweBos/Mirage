// Views/Host/HostScenes.swift
// Mirage

#if os(macOS)
import SwiftUI

/// Mirage Host's menu bar item and Settings.
struct HostScenes: Scene {
    let delegate: HostAppDelegate
    let colorScheme: ColorScheme?

    var body: some Scene {
        MenuBarExtra {
            HostMenuView()
                .environment(delegate.host)
                .preferredColorScheme(colorScheme)
        } label: {
            Image(systemName: delegate.host.statusSymbol)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .preferredColorScheme(colorScheme)
        }
    }
}
#endif
