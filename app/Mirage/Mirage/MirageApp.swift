// MirageApp.swift
// Mirage
//
// On macOS this is Mirage Host, a menu bar app; on iPhone and iPad it's the client.

import SwiftUI

@main
struct MirageApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(HostAppDelegate.self) private var appDelegate
    #else
    @UIApplicationDelegateAdaptor(ClientAppDelegate.self) private var appDelegate
    private var client: ClientViewModel { appDelegate.client }
    #endif
    @AppStorage(MiragePreferences.Key.appearance) private var appearance = AppAppearance.system.rawValue

    private var colorScheme: ColorScheme? {
        (LaunchOptions.appearance ?? AppAppearance(rawValue: appearance))?.colorScheme
    }

    var body: some Scene {
        #if os(macOS)
        HostScenes(delegate: appDelegate, colorScheme: colorScheme)
        #else
        WindowGroup {
            #if DEBUG
            if GalleryMode.isActive {
                GalleryRoot()
            } else {
                clientRoot
            }
            #else
            clientRoot
            #endif
        }
        .commands {
            MirageCommands(client: client)
        }
        #endif
    }

    #if os(iOS)
    private var clientRoot: some View {
        ClientRootView()
            .environment(client)
            .preferredColorScheme(colorScheme)
            .task { await client.start() }
    }
    #endif
}
