// Views/Client/ClientViewModel+Shortcuts.swift
// Mirage
//
// What Siri and the Shortcuts app ask of the client: connect to a Mac, or wake it.

import Foundation
import MirageKit

extension ClientViewModel {
    /// A Shortcut can run before the network browser has found anything, so paired Macs count too.
    func shortcutHost(id: String?) -> HostEndpoint? {
        let known = hosts + connection.pairedHosts.filter { paired in !hosts.contains { $0.id == paired.id } }
        let paired = known.filter(\.isPaired)
        if let id { return paired.first { $0.id == id } }
        let lastID = defaults.string(forKey: MiragePreferences.Key.lastHostID)
        return paired.first { $0.id == lastID } ?? paired.first
    }

    /// Connects to the Mac, or the last one used; staying put when already on it.
    func connectFromShortcut(hostID: String?) async {
        guard let host = shortcutHost(id: hostID) else { return }
        if connectedHost?.id == host.id { return }
        if connectedHost != nil { disconnect() }
        await connect(to: host)
    }

    @discardableResult
    func wakeFromShortcut(hostID: String?) -> HostEndpoint? {
        guard let host = shortcutHost(id: hostID) else { return nil }
        wake(host)
        return host
    }
}
