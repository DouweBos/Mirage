// HostViewModelTests.swift
// MirageTests

import Foundation
import MirageKit
import Testing
@testable import Mirage

@MainActor
struct HostViewModelTests {
    @Test func startFollowsDisplaysAndAdvertising() async {
        let host = HostViewModel.mock()
        await host.start()
        #expect(host.displays.map(\.id) == MockData.displays.map(\.id))
        #expect(host.displays.first?.isMain == true)
        #expect(host.advertising == .advertising(name: "Studio Mac"))
        #expect(host.statusSymbol == "display")
    }

    @Test func failedAdvertisingShowsAWarning() async {
        let advertiser = MockHostAdvertiser()
        advertiser.states = [.starting, .failed("No network")]
        let host = HostViewModel(displayProvider: MockDisplayProvider(), advertiser: advertiser)
        await host.start()
        #expect(host.statusSymbol == "display.trianglebadge.exclamationmark")
        #expect(host.statusText.contains("No network"))
    }

    @Test func regeneratingChangesTheCode() {
        let host = HostViewModel.mock()
        var generated: Set<String> = []
        for _ in 0..<5 {
            host.handle(.regeneratePairingCode)
            generated.insert(host.pairingCode.digits)
        }
        #expect(generated.count > 1)
    }
}
