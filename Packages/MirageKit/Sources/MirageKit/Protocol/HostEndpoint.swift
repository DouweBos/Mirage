// Protocol/HostEndpoint.swift
// MirageKit

import Foundation

/// A Mac the client found on the network or remembers from an earlier pairing.
public nonisolated struct HostEndpoint: Codable, Hashable, Identifiable, Sendable {
    /// What the Mac is, so the client can draw it; advertised in the TXT record.
    public enum Kind: String, Codable, Sendable { case laptop, desktop }

    /// The host key's fingerprint once known (advertised in Bonjour's TXT record), else the service name.
    public var id: String
    public var name: String
    /// The Bonjour service to connect to; nil while the Mac isn't on the network.
    public var serviceName: String?
    public var isPaired: Bool
    /// For Wake-on-LAN, learned once paired.
    public var macAddresses: [String]
    /// The last address it was reached at, for waking it when Bonjour can't see it.
    public var lastAddress: String?
    public var kind: Kind?

    public init(id: String, name: String, serviceName: String? = nil, isPaired: Bool = false, macAddresses: [String] = [],
                lastAddress: String? = nil, kind: Kind? = nil) {
        self.id = id
        self.name = name
        self.serviceName = serviceName
        self.isPaired = isPaired
        self.macAddresses = macAddresses
        self.lastAddress = lastAddress
        self.kind = kind
    }

    public var isOnline: Bool { serviceName != nil }

    /// The TXT record key carrying the host key's fingerprint.
    public static let fingerprintKey = "id"
    /// The TXT record key carrying `Kind`.
    public static let kindKey = "kind"
}
