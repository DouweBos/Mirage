// Views/Host/HostAppDelegate.swift
// Mirage

#if os(macOS)
import AppKit
import SwiftUI

/// Starts hosting at launch, before anyone opens the menu, so an iPhone or iPad can find the Mac right after login.
final class HostAppDelegate: NSObject, NSApplicationDelegate {
    let host = LaunchOptions.usesMockHost ? HostViewModel.mock() : HostViewModel.live()
    let updater = AppUpdater()
    private var statusWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await host.start() }
        if let action = LaunchOptions.action { host.handle(action) }
        if LaunchOptions.showsHostWindow { showStatusWindow() }
    }

    /// The menu bar window can't be opened from a script, so `-MirageHostWindow YES` shows the same view here.
    func showStatusWindow() {
        let view = HostMenuView().environment(host).environment(updater).preferredColorScheme(LaunchOptions.appearance?.colorScheme)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Mirage Host"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        statusWindow = window
    }
}
#endif
