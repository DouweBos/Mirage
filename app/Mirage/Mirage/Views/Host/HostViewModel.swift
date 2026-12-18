// Views/Host/HostViewModel.swift
// Mirage
//
// Mirage Host's state: whether the Mac is findable, the pairing code and the displays it can stream.

import Foundation
import MirageKit
import Observation

@MainActor
@Observable
final class HostViewModel {
    private(set) var advertising: AdvertisingState = .starting
    private(set) var displays: [DisplayInfo] = []
    private(set) var pairingCode: PairingCode

    @ObservationIgnored private let displayProvider: any DisplayProviderProtocol
    @ObservationIgnored private let advertiser: any HostAdvertiserProtocol
    @ObservationIgnored private var isStarted = false

    init(displayProvider: any DisplayProviderProtocol, advertiser: any HostAdvertiserProtocol,
         pairingCode: PairingCode = .random()) {
        self.displayProvider = displayProvider
        self.advertiser = advertiser
        self.pairingCode = pairingCode
    }

    var statusSymbol: String {
        if case .failed = advertising { return "display.trianglebadge.exclamationmark" }
        return "display"
    }

    var statusText: String {
        switch advertising {
        case .starting: "Starting…"
        case let .advertising(name): "Waiting for an iPhone or iPad · visible as \(name)"
        case let .failed(message): "Not visible on the network: \(message)"
        }
    }

    /// Follows displays and advertising until the app quits; returns early only when both streams end (mocks).
    func start() async {
        guard !isStarted else { return }
        isStarted = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.followDisplays() }
            group.addTask { await self.followAdvertising() }
        }
    }

    func regeneratePairingCode() {
        pairingCode = .random()
    }

    func handle(_ action: MirageAction) {
        switch action {
        case .regeneratePairingCode: regeneratePairingCode()
        default: break
        }
    }

    private func followDisplays() async {
        for await displays in displayProvider.displayUpdates() {
            self.displays = displays.sorted { $0.isMain && !$1.isMain }
        }
    }

    private func followAdvertising() async {
        for await state in advertiser.advertise() {
            advertising = state
        }
    }
}

extension HostViewModel {
    static func mock() -> HostViewModel {
        HostViewModel(displayProvider: MockDisplayProvider(), advertiser: MockHostAdvertiser(), pairingCode: MockData.pairingCode)
    }

    #if os(macOS)
    static func live() -> HostViewModel {
        HostViewModel(displayProvider: SystemDisplayProvider(), advertiser: BonjourHostAdvertiser())
    }
    #endif
}
