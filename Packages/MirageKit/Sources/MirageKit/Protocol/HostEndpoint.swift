// Protocol/HostEndpoint.swift
// MirageKit

import Foundation

/// A Mac the client found on the network or remembers from an earlier pairing.
public nonisolated struct HostEndpoint: Codable, Hashable, Identifiable, Sendable {
    /// The Bonjour service name, stable across launches.
    public let id: String
    public var name: String
    public var isPaired: Bool
    /// For Wake-on-LAN, learned once paired.
    public var macAddress: String?

    public init(id: String, name: String, isPaired: Bool = false, macAddress: String? = nil) {
        self.id = id
        self.name = name
        self.isPaired = isPaired
        self.macAddress = macAddress
    }
}
