// Gallery/GalleryRoot.swift
// Mirage
//
// `render` draws every story matching `-MirageGalleryFilter` in each of `-MirageGalleryThemes` to
// `-MirageGalleryOut` (a path on the Mac: the simulator shares its file system), writes `index.json` and exits.
// Captured from the app's own window, so sheets, menus and materials render as they ship. `browse` lists them.

#if DEBUG && os(iOS)
import SwiftUI
import UIKit

struct GalleryRoot: View {
    var body: some View {
        if GalleryMode.mode == "browse" { GalleryBrowser() } else { GalleryRenderer() }
    }
}

private struct GalleryRenderer: View {
    struct Entry: Encodable {
        let id: String
        let theme: String
        let path: String
    }

    @State private var stage: GalleryStage?
    @State private var story: GalleryStory?
    @State private var isLight = false
    /// A component's own height, so its PNG is cropped to it.
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        // Never empty: an empty root never appears, so its `.task` would never run.
        ZStack {
            Theme.background.ignoresSafeArea()
            if let stage, let story {
                if story.screen {
                    stage.view(story)
                } else {
                    VStack(spacing: 0) {
                        stage.view(story)
                            .padding(Theme.Spacing.lg)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .preferredColorScheme(isLight ? .light : .dark)
        .task { await run() }
    }

    private func run() async {
        let out = URL(fileURLWithPath: GalleryMode.value("MirageGalleryOut") ?? NSTemporaryDirectory() + "mirage-gallery")
        let filter = GalleryMode.value("MirageGalleryFilter") ?? ""
        let themes = (GalleryMode.value("MirageGalleryThemes") ?? "dark,light").split(separator: ",").map(String.init)
        let stories = GalleryStories.all.filter { filter.isEmpty || $0.id.contains(filter) }
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var entries: [Entry] = []
        for next in stories {
            let rotated = await rotate(to: next.orientation)
            for theme in themes {
                isLight = theme == "light"
                contentHeight = 0
                let fresh = await GalleryStage(story: next)
                // Windowed iPadOS won't rotate on request; a landscape-sized window of its own stands in.
                let window = rotated ? nil : landscapeWindow(fresh, story: next)
                if window == nil {
                    stage = fresh
                    story = next
                }
                // Lets views appear and attach their streams, then gives them a picture and time to settle.
                try? await Task.sleep(for: .milliseconds(300))
                if next.showsStills { fresh.showStills() }
                try? await Task.sleep(for: next.settle)
                let file = out.appendingPathComponent("\(next.id.replacingOccurrences(of: "/", with: "-")).\(theme).png")
                capture(window ?? keyWindow, cropHeight: next.screen ? nil : contentHeight, to: file)
                entries.append(Entry(id: next.id, theme: theme, path: file.path))
                window?.isHidden = true
                story = nil
                stage = nil
                fresh.client.disconnect()
                // Lets a sheet finish dismissing before the next story.
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        try? encoder.encode(entries).write(to: out.appendingPathComponent("index.json"))
        exit(stories.isEmpty ? 1 : 0)
    }

    private var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    private var keyWindow: UIWindow? {
        scene?.windows.first(where: \.isKeyWindow)
    }

    /// Whether the scene now has the story's orientation.
    private func rotate(to orientation: GalleryStory.Orientation) async -> Bool {
        guard let scene else { return false }
        let landscape = orientation == .landscape
        guard scene.interfaceOrientation.isLandscape != landscape else { return true }
        var failed = false
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeRight : .portrait)) { _ in failed = true }
        try? await Task.sleep(for: .milliseconds(700))
        return !failed && scene.interfaceOrientation.isLandscape == landscape
    }

    private func landscapeWindow(_ stage: GalleryStage, story: GalleryStory) -> UIWindow? {
        guard story.orientation == .landscape, let scene else { return nil }
        let size = scene.screen.bounds.size
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: max(size.width, size.height), height: min(size.width, size.height))
        window.overrideUserInterfaceStyle = isLight ? .light : .dark
        window.rootViewController = UIHostingController(rootView: ZStack {
            Theme.background.ignoresSafeArea()
            stage.view(story)
        })
        window.windowLevel = .normal + 1
        window.makeKeyAndVisible()
        return window
    }

    private func capture(_ window: UIWindow?, cropHeight: CGFloat?, to file: URL) {
        guard let window else { return }
        var bounds = window.bounds
        if let cropHeight, cropHeight > 0 {
            bounds.size.height = min(bounds.height, cropHeight + window.safeAreaInsets.top)
        }
        let image = UIGraphicsImageRenderer(bounds: bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: file)
    }
}

/// `-MirageGallery browse`: every story in a list, live and interactive.
private struct GalleryBrowser: View {
    @State private var selected: GalleryStory?
    @State private var stage: GalleryStage?
    @AppStorage("MirageGalleryBrowseLight") private var isLight = false

    var body: some View {
        NavigationStack {
            List(GalleryStories.all) { story in
                Button(story.id) { selected = story }
            }
            .navigationTitle("Gallery")
            .toolbar {
                Toggle("Light", isOn: $isLight)
            }
        }
        .fullScreenCover(item: $selected) { story in
            ZStack(alignment: .topTrailing) {
                Theme.background.ignoresSafeArea()
                if let stage { stage.view(story) }
                Button { selected = nil } label: { Image(systemName: "xmark.circle.fill").font(.title) }
                    .padding()
            }
            .task {
                let fresh = await GalleryStage(story: story)
                stage = fresh
                try? await Task.sleep(for: .milliseconds(300))
                if story.showsStills { fresh.showStills() }
            }
            .onDisappear {
                stage?.client.disconnect()
                stage = nil
            }
            .preferredColorScheme(isLight ? .light : .dark)
        }
        .preferredColorScheme(isLight ? .light : .dark)
    }
}
#endif
