// Security/DeviceIdentity.swift
// MirageKit
//
// A device's long-term key. Paired devices remember each other's public key; it authenticates every reconnect.

import CryptoKit
import Foundation

public nonisolated struct DeviceIdentity: Sendable {
    public let privateKey: Curve25519.KeyAgreement.PrivateKey

    public init(privateKey: Curve25519.KeyAgreement.PrivateKey = .init()) {
        self.privateKey = privateKey
    }

    public init(rawRepresentation: Data) throws {
        privateKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: rawRepresentation)
    }

    public var rawRepresentation: Data { privateKey.rawRepresentation }
    public var publicKey: Data { privateKey.publicKey.rawRepresentation }
    public var fingerprint: String { Self.fingerprint(of: publicKey) }

    /// Short, stable id for a public key: advertised over Bonjour and used to remember peers.
    public static func fingerprint(of publicKey: Data) -> String {
        SHA256.hash(data: publicKey).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
