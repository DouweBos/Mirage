// Gallery/GalleryStory.swift
// Mirage
//
// The iOS component gallery: every screen and component in a known state, on mocks, rendered to PNGs by
// `scripts/gallery.sh` or browsed in the app. Debug builds only.

#if DEBUG && os(iOS)
import MirageKit
import SwiftUI
import UIKit

/// `-MirageGallery render|browse`: the app comes up as the gallery instead of the client.
enum GalleryMode {
    static func value(_ key: String) -> String? {
        ProcessInfo.processInfo.environment[key] ?? UserDefaults.standard.string(forKey: key)
    }

    static var mode: String? { value("MirageGallery") }
    static var isActive: Bool { mode == "render" || mode == "browse" }
}

/// One gallery entry: a view in a known state, fed by mocks instead of a Mac.
struct GalleryStory: Identifiable {
    enum Orientation { case portrait, landscape }

    let id: String
    /// A whole screen (the window), or a component cropped to its own height.
    var screen = true
    var orientation = Orientation.portrait
    /// Runs before the client exists: set the mocks' hosts, failures and paired Macs.
    var configure: @MainActor (GalleryStage) -> Void = { _ in }
    /// Runs once the client exists, before the view appears: drive it into the state through its functions.
    var setup: @MainActor (GalleryStage) async -> Void = { _ in }
    /// Streams get a still desktop once their views are up, instead of waiting for video.
    var showsStills = true
    var settle: Duration = .milliseconds(900)
    let content: @MainActor () -> AnyView

    init(_ id: String, screen: Bool = true, orientation: Orientation = .portrait, showsStills: Bool = true,
         configure: @escaping @MainActor (GalleryStage) -> Void = { _ in },
         setup: @escaping @MainActor (GalleryStage) async -> Void = { _ in },
         settle: Duration = .milliseconds(900), @ViewBuilder content: @escaping @MainActor () -> some View) {
        self.id = id
        self.screen = screen
        self.orientation = orientation
        self.showsStills = showsStills
        self.configure = configure
        self.setup = setup
        self.settle = settle
        self.content = { AnyView(content()) }
    }
}

/// A fresh client per story on mocks and its own defaults, wired the way `MirageApp` wires the real one.
@MainActor
final class GalleryStage {
    let browser = MockHostBrowser()
    let connection = MockHostConnection()
    let clipboard = MockClipboard()
    let router = VideoRouter()
    let snapshots = MockSnapshotStore()
    let defaults: UserDefaults
    private(set) var client: ClientViewModel!

    init(story: GalleryStory) async {
        let suite = "MirageGallery.\(story.id)"
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)!
        story.configure(self)
        client = ClientViewModel(browser: browser, connection: connection, clipboard: clipboard, router: router, snapshots: snapshots,
                                 defaults: defaults)
        await story.setup(self)
    }

    func view(_ story: GalleryStory) -> some View {
        story.content().environment(client)
    }

    /// Runs a second of 60 fps video, two frames short, through the router so the stats have numbers to show.
    func playSecondOfVideo() {
        guard let id = client.activeDisplayID, let channel = client.channel(for: id, role: .main),
              let display = client.displays.first(where: { $0.id == id }) else { return }
        let start = ContinuousClock.now
        client.sampleStats(at: start)
        for sequence in UInt32(1)...62 where sequence != 20 && sequence != 40 {
            router.deliver(VideoPacket(channel: channel, codec: .hevc, isKeyframe: false, sequence: sequence, timestamp: 0,
                                       width: UInt16(display.pixelWidth / 2), height: UInt16(display.pixelHeight / 2),
                                       parameterSets: [], data: Data(count: 52_000)))
        }
        client.sampleStats(at: start + .seconds(1))
    }

    /// Fills every subscribed stream with a desktop at its display's shape.
    func showStills() {
        for (key, channel) in client.subscriptions {
            guard let display = client.displays.first(where: { $0.id == key.displayID }),
                  let image = GalleryDesktop.image(for: display) else { continue }
            router.showStill(image, on: channel)
        }
    }

    // Shortcuts for stories.

    /// Gives these Macs a last-seen screen, each with its own wallpaper.
    func giveSnapshots(_ ids: [String], width: Int = 1600, height: Int = 1000) {
        for (index, id) in ids.enumerated() {
            let display = DisplayInfo(id: UInt32(index + 1), name: "Finder", pixelWidth: width, pixelHeight: height)
            snapshots.images[id] = GalleryDesktop.image(for: display)
        }
    }

    func pairAll() {
        connection.pairedHosts = browser.hosts.map { var host = $0; host.isPaired = true; return host }
    }

    func connectFirst() async {
        await client.start()
        if let host = client.hosts.first { await client.connect(to: host) }
    }
}

enum GalleryStories {
    static var all: [GalleryStory] {
        HostListStories.all + SessionStories.all + StageStories.all + ComponentStories.all
    }
}
#endif
