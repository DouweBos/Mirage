// Domain/Host/HostServer.swift
// Mirage
//
// Mirage Host's network side: advertises the Mac, admits connections, gates pairing and runs a session per device.

#if os(macOS)
import AppKit
import MirageKit
import Network
import OSLog

final class HostServer: HostServerProtocol {
    private let services: HostServices
    private let log = Logger(subsystem: "dev.houwert.mirage", category: "server")
    private let trust = TrustStore(key: MiragePreferences.Key.trustedClients)
    private var throttle = PairingThrottle()
    private var listener: NWListener?
    private var pending: [UUID: HostSession] = [:]
    private var active: [HostSession] = []
    private var pairingSession: HostSession?
    private var displays: [DisplayInfo] = []
    private var continuation: AsyncStream<HostServerEvent>.Continuation?
    private var observers: [NSObjectProtocol] = []
    private var restartTask: Task<Void, Never>?
    private static let maximumSessions = 4

    init(services: HostServices) {
        self.services = services
    }

    func run() -> AsyncStream<HostServerEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
            continuation.yield(.trustedDevices(trust.peers))
            startListener()
            observeSystem()
            Task { await self.followDisplays() }
            Task { await self.followClipboard() }
        }
    }

    func cancelPairing() {
        pairingSession?.close(notice: "Pairing was cancelled on the Mac.")
    }

    func disconnectClient(id: String?) {
        for session in active where id == nil || session.clientFingerprint == id {
            session.close(notice: "Disconnected from the Mac.")
        }
    }

    func forgetDevice(id: String) {
        trust.remove(fingerprint: id)
        for session in active where session.clientFingerprint == id {
            session.close(notice: "This device was removed on the Mac. Pair it again.")
        }
        continuation?.yield(.trustedDevices(trust.peers))
    }

    // MARK: Listener

    private func startListener() {
        listener?.cancel()
        let parameters = FramedConnection.parameters()
        parameters.includePeerToPeer = true
        let listener: NWListener
        do {
            // A fixed port lets paired clients reach the Mac by address when Bonjour can't see it.
            listener = try (try? NWListener(using: parameters, on: NWEndpoint.Port(rawValue: MirageService.port)!))
                ?? NWListener(using: parameters)
        } catch {
            continuation?.yield(.advertising(.failed(error.localizedDescription)))
            scheduleRestart()
            return
        }
        let txt = NWTXTRecord([HostEndpoint.fingerprintKey: services.identity.fingerprint,
                               HostEndpoint.kindKey: NetworkInterfaces.deviceKind.rawValue])
        listener.service = NWListener.Service(name: services.hostName, type: MirageService.bonjourType, txtRecord: txt)
        listener.serviceRegistrationUpdateHandler = { [weak self] change in
            guard case let .add(endpoint) = change, case let .service(name, _, _, _) = endpoint else { return }
            Task { @MainActor in self?.continuation?.yield(.advertising(.advertising(name: name))) }
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard case let .failed(error) = state else { return }
            Task { @MainActor in
                self?.continuation?.yield(.advertising(.failed(error.localizedDescription)))
                self?.scheduleRestart()
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.accept(connection) }
        }
        continuation?.yield(.advertising(.starting))
        listener.start(queue: .main)
        self.listener = listener
    }

    private func scheduleRestart(after delay: Duration = .seconds(2)) {
        restartTask?.cancel()
        restartTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            startListener()
        }
    }

    private func observeSystem() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.active.forEach { $0.close(notice: "The Mac went to sleep.") }
                self?.listener?.cancel()
            }
        })
        // Interfaces and addresses may have changed while asleep; a fresh listener re-registers with Bonjour.
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRestart(after: .seconds(1)) }
        })
    }

    private func accept(_ connection: NWConnection) {
        // Unauthenticated connections are cheap to open; cap them so a flood can't exhaust the Mac.
        guard pending.count < 8 else {
            log.error("refused \(String(describing: connection.endpoint), privacy: .public): too many pending")
            connection.cancel()
            return
        }
        log.notice("accepted \(String(describing: connection.endpoint), privacy: .public)")
        let session = HostSession(connection: FramedConnection(connection: connection, label: "host.session"),
                                  services: services, trust: trust, server: self)
        pending[session.id] = session
        session.start()
    }

    // MARK: Session callbacks

    /// Whether an untrusted device may try to pair now; counts the attempt.
    func admitPairing(_ session: HostSession) -> String? {
        if pairingSession != nil { return "The Mac is pairing with another device. Try again in a moment." }
        guard throttle.allowsAttempt() else { return "Too many pairing attempts. Wait a few minutes and try again." }
        return nil
    }

    func beginPairing(_ session: HostSession, deviceName: String) -> PairingCode {
        let code = LaunchOptions.pairingCode ?? PairingCode.random()
        pairingSession = session
        let request = PairingRequest(id: session.id, deviceName: deviceName, code: code)
        continuation?.yield(.pairing(request))
        services.notifier.showPairing(request)
        return code
    }

    func pairingFinished(_ session: HostSession, peer: TrustedPeer?) {
        guard pairingSession === session else { return }
        pairingSession = nil
        services.notifier.clear()
        continuation?.yield(.pairing(nil))
        if let peer {
            trust.trust(peer)
            continuation?.yield(.trustedDevices(trust.peers))
        }
    }

    /// A trusted device said hello. A device reconnecting replaces its own old session; past four, the oldest makes room.
    func activate(_ session: HostSession) {
        pending[session.id] = nil
        active.filter { $0 !== session && $0.clientFingerprint == session.clientFingerprint }.forEach { $0.close(notice: nil) }
        if active.count >= Self.maximumSessions, let oldest = active.first {
            oldest.close(notice: "\(session.clientName) connected to this Mac.")
        }
        active.append(session)
        services.power.preventDisplaySleep(true)
        session.displaysChanged(displays)
        publishClient()
    }

    func sessionChanged(_ session: HostSession) {
        if active.contains(where: { $0 === session }) { publishClient() }
    }

    func sessionClosed(_ session: HostSession) {
        pending[session.id] = nil
        pairingFinished(session, peer: nil)
        guard active.contains(where: { $0 === session }) else { return }
        active.removeAll { $0 === session }
        if active.isEmpty { services.power.preventDisplaySleep(false) }
        publishClient()
    }

    private func publishClient() {
        continuation?.yield(.clients(active.map {
            ConnectedClient(id: $0.clientFingerprint, name: $0.clientName, streamCount: $0.streamCount)
        }))
    }

    // MARK: Displays and clipboard

    var currentDisplays: [DisplayInfo] { displays }

    private func followDisplays() async {
        for await displays in services.displays.displayUpdates() {
            self.displays = displays
            active.forEach { $0.displaysChanged(displays) }
        }
    }

    private func followClipboard() async {
        for await item in services.clipboard.changes() {
            active.forEach { $0.send(.clipboard(item)) }
        }
    }
}
#endif
