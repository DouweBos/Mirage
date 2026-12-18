// Gallery/Stories/HostListStories.swift
// Mirage
//
// The Macs list and pairing: empty, mixed, failures, and the code sheet.

#if DEBUG && os(iOS)
// Stories read as `GalleryStory(id, setup: …) { view }`: the view trails, like SwiftUI content.
// swiftlint:disable multiple_closures_with_trailing_closure
import MirageKit
import SwiftUI

enum HostListStories {
    /// One paired, one new, one asleep: what a real list looks like after a while.
    static let asleep = HostEndpoint(id: "5e6f7a8b9c0d1e2f", name: "Office iMac", isPaired: true,
                                     macAddresses: ["3c:22:fb:00:00:02"], lastAddress: "192.168.1.24")

    static func mixed(_ stage: GalleryStage) {
        stage.connection.pairedHosts = [{ var host = MockData.hosts[0]; host.isPaired = true; return host }(), asleep]
        stage.giveSnapshots([MockData.hosts[0].id, asleep.id])
    }

    static var all: [GalleryStory] {
        [
            GalleryStory("hosts/searching", configure: { $0.browser.hosts = [] }, setup: { await $0.client.start() }) {
                ClientRootView()
            },
            GalleryStory("hosts/list", configure: mixed, setup: { await $0.client.start() }) {
                ClientRootView()
            },
            GalleryStory("hosts/ultrawide", configure: { stage in
                mixed(stage)
                stage.giveSnapshots(MockData.hosts.map(\.id), width: 3440, height: 1440)
            }, setup: { await $0.client.start() }) {
                ClientRootView()
            },
            GalleryStory("hosts/first-run", configure: { $0.browser.hosts = [MockData.hosts[1]] }, setup: { await $0.client.start() }) {
                ClientRootView()
            },
            GalleryStory("hosts/connect-failed", configure: { stage in
                mixed(stage)
                stage.connection.failsToConnect = true
            }, setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("hosts/woke-mac", configure: mixed, setup: { stage in
                await stage.client.start()
                stage.client.wake(asleep)
            }) {
                ClientRootView()
            },
            GalleryStory("pairing/enter-code", setup: { await $0.connectFirst() }) {
                ClientRootView()
            },
            GalleryStory("pairing/wrong-code", setup: { stage in
                await stage.connectFirst()
                await stage.client.submitPairingCode("000000")
            }) {
                ClientRootView()
            },
            GalleryStory("settings") {
                NavigationStack { SettingsView() }
            }
        ]
    }
}
// swiftlint:enable multiple_closures_with_trailing_closure
#endif
