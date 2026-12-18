// Views/Client/ClientViewModel.swift
// Mirage
//
// The client's state: the Macs on the network, pairing, the session and its reconnects. Streams and options
// live in ClientViewModel+Streams.swift.

import CoreGraphics
import Foundation
import MirageKit
import Observation

@MainActor
@Observable
final class ClientViewModel {
    enum Phase: Equatable {
        case browsing
        case connecting(HostEndpoint)
        case pairing(HostEndpoint)
        case connected(HostEndpoint)
        case reconnecting(HostEndpoint)
    }

    private(set) var hosts: [HostEndpoint] = []
    private(set) var phase: Phase = .browsing
    private(set) var errorMessage: String?
    /// A transient message from the Mac, shown over the stream.
    private(set) var notice: String?
    var hostInfo: HostInfo?
    var displays: [DisplayInfo] = []
    var selectedDisplayID: UInt32?
    var showsAllDisplays = false
    /// A second display shown next to the selected one; nil shows one display.
    var splitDisplayID: UInt32?
    var splitAxis: SplitAxis
    /// The pane that takes the keyboard in a split.
    var focusedDisplayID: UInt32?
    var subscriptions: [StreamKey: UInt8] = [:]
    var streamsAudio: Bool
    var usesTouchMode: Bool
    /// Displays start zoomed in to fill the screen, panning after the pointer; otherwise they start fitted.
    var zoomsToFill: Bool
    /// Where the Mac's pointer is, as the Mac last reported it.
    var macPointer: PointerPosition?
    /// The display this device last moved the pointer on, and when: reports from before that are stale.
    @ObservationIgnored var drivenPointer: (display: UInt32, at: ContinuousClock.Instant)?
    /// Where a pinch left each display's zoom, relative to fit; none means resting at fit or fill.
    @ObservationIgnored var displayZooms: [UInt32: Double] = [:]
    var matchesDeviceResolution: Bool
    /// The Mac keeps moving its focused window onto this device's own display.
    var followsFocus: Bool
    /// The Mac's own monitors stay black while this device is connected.
    var hidesMacScreen: Bool
    var externalScreenSize: CGSize?
    var showsStats: Bool
    /// Live numbers for the active display while `showsStats` is on.
    var stats: StreamStats?
    @ObservationIgnored var statsTask: Task<Void, Never>?
    @ObservationIgnored var statsSample: (channel: UInt8, at: ContinuousClock.Instant)?
    /// How often the stats refresh; the gallery stretches it so its numbers hold still.
    @ObservationIgnored var statsInterval: Duration = .seconds(1)
    /// The last picture of each Mac's screen, by host id.
    var snapshots: [String: CGImage] = [:]

    @ObservationIgnored let connection: any HostConnectionProtocol
    @ObservationIgnored let router: VideoRouter
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let snapshotStore: any SnapshotStoreProtocol
    @ObservationIgnored var nextChannel: UInt8 = 0
    @ObservationIgnored var requestedVirtualDisplay = false
    @ObservationIgnored private let browser: any HostBrowserProtocol
    @ObservationIgnored let clipboard: any ClipboardProtocol
    @ObservationIgnored private var foundHosts: [HostEndpoint] = []
    @ObservationIgnored private var pendingAction: MirageAction?
    @ObservationIgnored private var sessionTasks: [Task<Void, Never>] = []
    @ObservationIgnored private var suspendedHost: HostEndpoint?
    @ObservationIgnored private var didAutoConnect = false
    /// Lets the host list draw before connecting by itself, so the Mac's card can zoom into the stream.
    @ObservationIgnored var autoConnectDelay: Duration = .zero

    init(browser: any HostBrowserProtocol, connection: any HostConnectionProtocol, clipboard: any ClipboardProtocol,
         router: VideoRouter = VideoRouter(), snapshots: any SnapshotStoreProtocol = MockSnapshotStore(),
         defaults: UserDefaults = .standard, launchAction: MirageAction? = nil) {
        self.browser = browser
        self.connection = connection
        self.clipboard = clipboard
        self.router = router
        self.defaults = defaults
        snapshotStore = snapshots
        self.snapshots = snapshots.loadAll()
        pendingAction = launchAction
        streamsAudio = defaults.bool(forKey: MiragePreferences.Key.streamsAudio)
        usesTouchMode = defaults.bool(forKey: MiragePreferences.Key.usesTouchMode)
        zoomsToFill = defaults.bool(forKey: MiragePreferences.Key.zoomsToFill)
        matchesDeviceResolution = defaults.bool(forKey: MiragePreferences.Key.matchesDeviceResolution)
        followsFocus = defaults.bool(forKey: MiragePreferences.Key.followsFocus)
        hidesMacScreen = defaults.bool(forKey: MiragePreferences.Key.hidesMacScreen)
        showsStats = defaults.bool(forKey: MiragePreferences.Key.showsStats)
        splitAxis = defaults.string(forKey: MiragePreferences.Key.splitAxis).flatMap(SplitAxis.init(rawValue:)) ?? .sideBySide
    }

    var isConnected: Bool {
        if case .connected = phase { return true }
        return false
    }

    var connectedHost: HostEndpoint? {
        switch phase {
        case let .connected(host), let .reconnecting(host): host
        default: nil
        }
    }

    var selectedDisplay: DisplayInfo? {
        displays.first { $0.id == selectedDisplayID }
    }

    func start() async {
        mergeHosts()
        for await found in browser.hostUpdates() {
            foundHosts = found
            mergeHosts()
            await afterHostsChanged()
        }
    }

    /// A paired Mac connects straight away; a new one asks for the code it shows once the connection is up.
    func connect(to host: HostEndpoint) async {
        errorMessage = nil
        phase = .connecting(host)
        if !host.isOnline, host.isPaired { connection.wake(host) }
        do {
            let stage = try await connection.connect(to: host)
            // Cancelled while it was still connecting.
            guard case .connecting = phase else { return }
            await apply(stage, host: host)
        } catch {
            guard case .connecting = phase else { return }
            fail(error)
        }
    }

    func submitPairingCode(_ text: String) async {
        guard case let .pairing(host) = phase, let code = PairingCode(text) else { return }
        do {
            var paired = host
            paired.isPaired = true
            await apply(try await connection.pair(code: code), host: paired)
            mergeHosts()
        } catch {
            // The Mac shows a fresh code for the next try; reconnecting gets the session it belongs to.
            let message = error.localizedDescription
            await connect(to: host)
            errorMessage = message
        }
    }

    func cancelPairing() {
        guard case .pairing = phase else { return }
        connection.disconnect()
        phase = .browsing
        errorMessage = nil
    }

    func disconnect() {
        suspendedHost = nil
        endSession()
        phase = .browsing
    }

    func wake(_ host: HostEndpoint) {
        connection.wake(host)
        notice = "Sent a wake-up to \(host.name)."
    }

    func forget(_ host: HostEndpoint) {
        connection.forget(hostID: host.id)
        forgetSnapshot(of: host)
        forgetSession(of: host.id)
        if defaults.string(forKey: MiragePreferences.Key.lastHostID) == host.id {
            defaults.removeObject(forKey: MiragePreferences.Key.lastHostID)
        }
        mergeHosts()
    }

    func dismissError() { errorMessage = nil }
    func dismissNotice() { notice = nil }

    func show(notice text: String) { notice = text }

    /// iOS suspends the app in the background, which ends the connection anyway; leave cleanly and come back.
    func sceneDidEnterBackground() {
        guard let host = connectedHost else { return }
        suspendedHost = host
        endSession()
        phase = .browsing
    }

    func sceneDidBecomeActive() async {
        guard let host = suspendedHost else { return }
        suspendedHost = nil
        await connect(to: hosts.first { $0.id == host.id } ?? host)
    }

    func handle(_ action: MirageAction) async {
        switch action {
        case .connectFirstHost: if let host = hosts.first { await connect(to: host) }
        case .nextDisplay: selectNextDisplay()
        case .previousDisplay: selectPreviousDisplay()
        case .toggleAllDisplays: toggleAllDisplays()
        case .toggleSplit: toggleSplit()
        case .toggleZoomToFill: setZoomsToFill(!zoomsToFill)
        case .moveWindowHere: moveFocusedWindowHere()
        case .disconnect: disconnect()
        case .cancelPairing: cancelPairing()
        }
    }

    // MARK: Session

    private func apply(_ stage: ConnectStage, host: HostEndpoint) async {
        switch stage {
        case .needsCode:
            phase = .pairing(host)
            if let code = LaunchOptions.pairingCode, errorMessage == nil { await submitPairingCode(code.digits) }
        case let .ready(info, displays):
            beginSession(host: host, info: info, displays: displays)
        }
    }

    private func beginSession(host: HostEndpoint, info: HostInfo, displays: [DisplayInfo]) {
        var host = host
        host.isPaired = true
        hostInfo = info
        subscriptions = [:]
        self.displays = displays
        restoreSession(of: host.id)
        if selectedDisplayID.map({ id in !displays.contains { $0.id == id } }) ?? true {
            selectedDisplayID = (displays.first(where: \.isMain) ?? displays.first)?.id
        }
        phase = .connected(host)
        defaults.set(host.id, forKey: MiragePreferences.Key.lastHostID)
        let events = connection.events()
        sessionTasks.forEach { $0.cancel() }
        sessionTasks = [
            Task { [weak self] in
                for await event in events { self?.handle(event) }
            },
            Task { [weak self, clipboard] in
                for await item in clipboard.changes() { self?.connection.send(.clipboard(item)) }
            }
        ]
        if streamsAudio { connection.send(.setAudio(enabled: true)) }
        if hidesMacScreen { connection.send(.setCurtain(drawn: true)) }
        requestedVirtualDisplay = false
        if matchesDeviceResolution { requestVirtualDisplay() }
        if followsFocus { connection.send(.followFocus(deviceDisplayRequest)) }
        updateSubscriptions()
        if showsStats { startStats() }
    }

    private func handle(_ event: SessionEvent) {
        switch event {
        case let .displays(list): displaysChanged(list)
        case .streamStarted: break
        case let .streamEnded(channel): subscriptions = subscriptions.filter { $0.value != channel }
        case let .notice(text): notice = text
        case let .clipboard(item): clipboard.write(item)
        case let .pointer(position): followMacPointer(position)
        case let .roundTrip(milliseconds): measuredRoundTrip(milliseconds)
        case let .closed(reason): sessionClosed(unexpectedly: reason != nil)
        }
    }

    private func sessionClosed(unexpectedly: Bool) {
        guard let host = connectedHost else { return }
        rememberSession(of: host.id)
        stopStats()
        sessionTasks.forEach { $0.cancel() }
        sessionTasks = []
        subscriptions = [:]
        if unexpectedly {
            Task { await reconnect(to: host) }
        } else {
            phase = .browsing
            errorMessage = notice ?? "\(host.name) ended the session."
            notice = nil
        }
    }

    /// Wi-Fi hiccups and sleeping Macs come back within seconds; retry with backoff before giving up.
    private func reconnect(to host: HostEndpoint) async {
        phase = .reconnecting(host)
        if !(hosts.first { $0.id == host.id }?.isOnline ?? false) { connection.wake(host) }
        for delay in [0.5, 1, 2, 4, 8, 8] {
            try? await Task.sleep(for: .seconds(delay))
            guard case .reconnecting = phase else { return }
            let target = hosts.first { $0.id == host.id } ?? host
            if let stage = try? await connection.connect(to: target) {
                await apply(stage, host: target)
                return
            }
        }
        phase = .browsing
        errorMessage = MirageError.hostUnreachable(name: host.name).localizedDescription
    }

    private func endSession() {
        if let host = connectedHost { rememberSession(of: host.id) }
        stopStats()
        sessionTasks.forEach { $0.cancel() }
        sessionTasks = []
        subscriptions = [:]
        connection.disconnect()
        displays = []
        hostInfo = nil
        showsAllDisplays = false
    }

    private func fail(_ error: Error) {
        connection.disconnect()
        errorMessage = error.localizedDescription
        phase = .browsing
    }

    // MARK: Hosts

    private func mergeHosts() {
        let paired = connection.pairedHosts
        var merged = foundHosts.map { found -> HostEndpoint in
            guard let known = paired.first(where: { $0.id == found.id }) else { return found }
            var host = found
            host.isPaired = true
            host.macAddresses = known.macAddresses
            host.lastAddress = known.lastAddress
            host.kind = host.kind ?? known.kind
            return host
        }
        merged += paired.filter { known in !foundHosts.contains { $0.id == known.id } }
        hosts = merged
    }

    private func afterHostsChanged() async {
        if let action = pendingAction, !hosts.isEmpty {
            pendingAction = nil
            try? await Task.sleep(for: autoConnectDelay)
            await handle(action)
            return
        }
        // Open straight into the last Mac, the way a second screen should.
        guard !didAutoConnect, case .browsing = phase, let lastID = defaults.string(forKey: MiragePreferences.Key.lastHostID),
              let host = hosts.first(where: { $0.id == lastID && $0.isOnline && $0.isPaired }) else { return }
        didAutoConnect = true
        try? await Task.sleep(for: autoConnectDelay)
        guard case .browsing = phase else { return }
        await connect(to: host)
    }
}

extension ClientViewModel {
    static func live() -> ClientViewModel {
        let router = VideoRouter()
        return ClientViewModel(browser: BonjourHostBrowser(), connection: LiveHostConnection(router: router, audio: AudioPlayer()),
                               clipboard: SystemClipboard(), router: router, snapshots: FileSnapshotStore(), launchAction: LaunchOptions.action)
    }

    static func mock(defaults: UserDefaults = .standard) -> ClientViewModel {
        ClientViewModel(browser: MockHostBrowser(), connection: MockHostConnection(), clipboard: MockClipboard(), defaults: defaults,
                        launchAction: LaunchOptions.action)
    }
}
