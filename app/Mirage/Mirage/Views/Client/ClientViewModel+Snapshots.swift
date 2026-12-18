// Views/Client/ClientViewModel+Snapshots.swift
// Mirage
//
// How the host list presents Macs: which one leads, and the last picture of each one's screen.

import CoreGraphics
import Foundation
import MirageKit

extension ClientViewModel {
    /// The Mac most likely wanted: the last one used if it's around, else a paired one that's online.
    var featuredHost: HostEndpoint? {
        let lastID = defaults.string(forKey: MiragePreferences.Key.lastHostID)
        return hosts.first { $0.id == lastID && $0.isOnline }
            ?? hosts.first { $0.isPaired && $0.isOnline }
            ?? hosts.first { $0.isOnline }
            ?? hosts.first
    }

    var otherHosts: [HostEndpoint] {
        hosts.filter { $0.id != featuredHost?.id }
    }

    func snapshot(of host: HostEndpoint) -> CGImage? {
        snapshots[host.id]
    }

    /// A fresh picture of the connected Mac's screen, kept for the host list.
    func recordSnapshot(_ image: CGImage) {
        guard let host = connectedHost else { return }
        snapshots[host.id] = image
        snapshotStore.save(image, for: host.id)
    }

    func forgetSnapshot(of host: HostEndpoint) {
        snapshots[host.id] = nil
        snapshotStore.remove(hostID: host.id)
    }
}
