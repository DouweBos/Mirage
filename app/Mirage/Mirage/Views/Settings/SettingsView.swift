// Views/Settings/SettingsView.swift
// Mirage

import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            SettingsSections()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Settings")
        #if os(macOS)
        .frame(width: 420)
        #endif
    }
}

/// The settings themselves, shared by the Mac's Settings window and the iPhone and iPad settings sheet.
struct SettingsSections: View {
    @AppStorage(MiragePreferences.Key.appearance) private var appearance = AppAppearance.system.rawValue

    var body: some View {
        Section("Appearance") {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppAppearance.allCases) { Text($0.title).tag($0.rawValue) }
            }
        }
        #if os(macOS)
        TrustedDevicesSection()
        LoginItemSection()
        UpdatesSection()
        #endif
    }
}

#Preview {
    SettingsView()
    #if os(macOS)
        .environment(AppUpdater())
        .environment(HostViewModel.mock())
    #endif
}
