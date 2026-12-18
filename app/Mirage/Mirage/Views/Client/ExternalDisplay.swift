// Views/Client/ExternalDisplay.swift
// Mirage
//
// A monitor attached to the iPad shows another of the Mac's displays instead of mirroring the iPad.

#if os(iOS)
import MirageKit
import SwiftUI
import UIKit

/// Owns the client so the external display's scene, which SwiftUI doesn't manage, can reach it.
final class ClientAppDelegate: NSObject, UIApplicationDelegate {
    let client: ClientViewModel = {
        let client = LaunchOptions.usesMockHost ? ClientViewModel.mock() : ClientViewModel.live()
        client.autoConnectDelay = .milliseconds(700)
        return client
    }()
    private(set) static weak var current: ClientAppDelegate?

    override init() {
        super.init()
        Self.current = self
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowExternalDisplayNonInteractive {
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
        }
        return configuration
    }
}

final class ExternalDisplaySceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene, let client = ClientAppDelegate.current?.client else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ExternalDisplayView().environment(client))
        window.isHidden = false
        self.window = window
        client.externalScreenChanged(scene.screen.nativeBounds.size)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        ClientAppDelegate.current?.client.externalScreenChanged(nil)
        window = nil
    }
}

struct ExternalDisplayView: View {
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        ZStack {
            GlowBackdrop()
            if let id = client.externalDisplayID, let display = client.displays.first(where: { $0.id == id }) {
                StreamSurface(display: display, role: .external)
            } else {
                EmptyStateView(systemImage: "display.2", title: "Mirage",
                               subtitle: "Connect to a Mac on the iPad to show one of its displays here.")
                    .frame(maxWidth: 420)
                    .glassCard(padding: Theme.Spacing.xl)
            }
        }
        .environment(\.colorScheme, .dark)
    }
}
#endif
