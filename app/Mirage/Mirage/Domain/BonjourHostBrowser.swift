// Domain/BonjourHostBrowser.swift
// Mirage

import Foundation
import MirageKit
import Network

/// Browses for `_mirage._tcp` services; each one is a Mac running Mirage Host.
final class BonjourHostBrowser: HostBrowserProtocol {
    func hostUpdates() -> AsyncStream<[HostEndpoint]> {
        AsyncStream { continuation in
            let browser = NWBrowser(for: .bonjour(type: MirageService.bonjourType, domain: nil), using: .tcp)
            browser.browseResultsChangedHandler = { results, _ in
                let hosts = results.compactMap { result -> HostEndpoint? in
                    guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                    return HostEndpoint(id: name, name: name)
                }
                continuation.yield(hosts.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
            }
            continuation.onTermination = { _ in browser.cancel() }
            browser.start(queue: .main)
        }
    }
}
