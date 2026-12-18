// Domain/Client/BonjourHostBrowser.swift
// Mirage

import Foundation
import MirageKit
import Network

/// Browses for `_mirage._tcp` services; each one is a Mac running Mirage Host, identified by its key's fingerprint.
final class BonjourHostBrowser: HostBrowserProtocol {
    func hostUpdates() -> AsyncStream<[HostEndpoint]> {
        AsyncStream { continuation in
            let session = BrowseSession(continuation: continuation)
            continuation.onTermination = { _ in Task { @MainActor in session.stop() } }
            session.start()
        }
    }
}

/// Browsing fails when the network goes away; it starts over a moment later rather than going quiet.
private final class BrowseSession {
    private let continuation: AsyncStream<[HostEndpoint]>.Continuation
    private var browser: NWBrowser?
    private var isStopped = false

    init(continuation: AsyncStream<[HostEndpoint]>.Continuation) {
        self.continuation = continuation
    }

    func start() {
        guard !isStopped else { return }
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: MirageService.bonjourType, domain: nil), using: parameters)
        browser.browseResultsChangedHandler = { [continuation] results, _ in
            continuation.yield(Self.hosts(from: results))
        }
        browser.stateUpdateHandler = { [weak self] state in
            guard case .failed = state else { return }
            Task { @MainActor in
                self?.browser?.cancel()
                try? await Task.sleep(for: .seconds(3))
                self?.start()
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        isStopped = true
        browser?.cancel()
    }

    nonisolated private static func hosts(from results: Set<NWBrowser.Result>) -> [HostEndpoint] {
        let hosts = results.compactMap { result -> HostEndpoint? in
            guard case let .service(name, _, _, _) = result.endpoint else { return nil }
            var fingerprint: String?
            var kind: HostEndpoint.Kind?
            if case let .bonjour(txt) = result.metadata {
                fingerprint = txt[HostEndpoint.fingerprintKey]
                kind = txt[HostEndpoint.kindKey].flatMap(HostEndpoint.Kind.init(rawValue:))
            }
            return HostEndpoint(id: fingerprint ?? name, name: name, serviceName: name, kind: kind)
        }
        // The same Mac shows up once per interface (Wi-Fi, Ethernet, peer-to-peer).
        var seen = Set<String>()
        return hosts.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
