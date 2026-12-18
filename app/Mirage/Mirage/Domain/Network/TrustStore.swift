// Domain/Network/TrustStore.swift
// Mirage
//
// The devices this one has paired with: Macs on the client, iPhones and iPads on the host.

import Foundation
import MirageKit

nonisolated struct TrustedPeer: Codable, Hashable, Identifiable, Sendable {
    var publicKey: Data
    var name: String
    var pairedAt: Date
    var macAddresses: [String] = []
    var lastAddress: String?
    /// Raw `HostEndpoint.Kind`, remembered so an offline Mac still shows the right icon.
    var kind: String?

    var id: String { DeviceIdentity.fingerprint(of: publicKey) }
}

/// Read from network queues during handshakes, so it locks rather than living on the main actor.
nonisolated final class TrustStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    init(key: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.key = key
    }

    var peers: [TrustedPeer] {
        lock.withLock { load() }
    }

    func trusts(_ publicKey: Data) -> Bool {
        peers.contains { $0.publicKey == publicKey }
    }

    func peer(withFingerprint fingerprint: String) -> TrustedPeer? {
        peers.first { $0.id == fingerprint }
    }

    func trust(_ peer: TrustedPeer) {
        update { peers in
            peers.removeAll { $0.publicKey == peer.publicKey }
            peers.append(peer)
        }
    }

    func update(fingerprint: String, _ change: (inout TrustedPeer) -> Void) {
        update { peers in
            guard let index = peers.firstIndex(where: { $0.id == fingerprint }) else { return }
            change(&peers[index])
        }
    }

    func remove(fingerprint: String) {
        update { $0.removeAll { $0.id == fingerprint } }
    }

    private func update(_ change: (inout [TrustedPeer]) -> Void) {
        lock.withLock {
            var peers = load()
            change(&peers)
            defaults.set(try? JSONEncoder().encode(peers), forKey: key)
        }
        NotificationCenter.default.post(name: .trustStoreDidChange, object: self)
    }

    private func load() -> [TrustedPeer] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([TrustedPeer].self, from: data)) ?? []
    }
}

extension Notification.Name {
    nonisolated static let trustStoreDidChange = Notification.Name("MirageTrustStoreDidChange")
}
