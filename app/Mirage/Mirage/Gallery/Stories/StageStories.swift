// Gallery/Stories/StageStories.swift
// Mirage
//
// A connected Mac: one display, all of them, notices, and the external monitor.

#if DEBUG && os(iOS)
// Stories read as `GalleryStory(id, setup: …) { view }`: the view trails, like SwiftUI content.
// swiftlint:disable multiple_closures_with_trailing_closure
import MirageKit
import SwiftUI

enum SessionStories {
    static var all: [GalleryStory] {
        [
            GalleryStory("session/connecting", configure: { stage in
                stage.pairAll()
                stage.giveSnapshots([MockData.hosts[0].id])
                stage.connection.hangs = true
            }, setup: { stage in
                await stage.client.start()
                let host = stage.client.hosts[0]
                Task { await stage.client.connect(to: host) }
            }) {
                ClientRootView()
            },
            GalleryStory("session/reconnecting", configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.connection.hangs = true
                stage.connection.emit(.closed("Lost the connection to the Mac."))
            }) {
                ClientRootView()
            }
        ]
    }
}

enum StageStories {
    private static func connected(_ stage: GalleryStage) async {
        stage.pairAll()
        await stage.connectFirst()
    }

    static var all: [GalleryStory] {
        [
            GalleryStory("stage/display", orientation: .landscape, configure: { $0.pairAll() }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("stage/ultrawide", orientation: .landscape, configure: { stage in
                stage.pairAll()
                stage.connection.displays = [MockData.ultrawide, MockData.displays[1]]
            }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("stage/ultrawide-fill", orientation: .landscape, configure: { stage in
                stage.pairAll()
                stage.connection.displays = [MockData.ultrawide, MockData.displays[1]]
            }, setup: { stage in
                stage.client.setZoomsToFill(true)
                await stage.connectFirst()
            }) {
                ClientRootView()
            },
            GalleryStory("stage/immersive", orientation: .landscape, configure: { $0.pairAll() }, setup: { await $0.connectFirst() }) {
                DisplayStageView(host: MockData.hosts[0], startsImmersive: true)
            },
            GalleryStory("stage/split", orientation: .landscape, configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.client.toggleSplit()
            }) {
                ClientRootView()
            },
            GalleryStory("stage/split-stacked", configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.client.setSplitAxis(.stacked)
                stage.client.toggleSplit()
            }) {
                ClientRootView()
            },
            GalleryStory("stage/display-portrait", configure: { $0.pairAll() }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("stage/all-displays", orientation: .landscape, configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.client.toggleAllDisplays()
            }) {
                ClientRootView()
            },
            GalleryStory("stage/one-display", orientation: .landscape, configure: { stage in
                stage.pairAll()
                stage.connection.displays = [MockData.displays[0]]
            }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("stage/notice", orientation: .landscape, configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.connection.emit(.notice("Mirage Host needs Screen Recording and Accessibility access. Open its menu on the Mac to allow them."))
            }) {
                ClientRootView()
            },
            GalleryStory("stage/stats", orientation: .landscape, configure: { $0.pairAll() }, setup: { stage in
                stage.client.statsInterval = .seconds(600)
                stage.client.setShowsStats(true)
                await stage.connectFirst()
                stage.playSecondOfVideo()
            }) {
                ClientRootView()
            },
            GalleryStory("stage/waiting-for-video", orientation: .landscape, showsStills: false,
                         configure: { $0.pairAll() }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("external/idle", orientation: .landscape) {
                ExternalDisplayView()
            },
            GalleryStory("external/streaming", orientation: .landscape, configure: { $0.pairAll() }, setup: { stage in
                await stage.connectFirst()
                stage.client.externalScreenChanged(CGSize(width: 3840, height: 2160))
            }) {
                ExternalDisplayView()
            }
        ]
    }
}
// swiftlint:enable multiple_closures_with_trailing_closure
#endif
