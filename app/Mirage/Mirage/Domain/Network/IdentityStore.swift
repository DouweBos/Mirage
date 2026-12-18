// Domain/Network/IdentityStore.swift
// Mirage
//
// This device's identity key, kept in the Keychain so pairings survive reinstalls of the app bundle.

import Foundation
import MirageKit
import Security

protocol IdentityStoreProtocol: AnyObject, Sendable {
    func identity() -> DeviceIdentity
}

nonisolated final class KeychainIdentityStore: IdentityStoreProtocol, @unchecked Sendable {
    private let service = "dev.houwert.mirage.identity"
    private let lock = NSLock()
    private var cached: DeviceIdentity?

    func identity() -> DeviceIdentity {
        lock.withLock {
            if let cached { return cached }
            let identity = load() ?? loadFallback() ?? create()
            cached = identity
            return identity
        }
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "device"]
    }

    private func load() -> DeviceIdentity? {
        var item: CFTypeRef?
        var search = query
        search[kSecReturnData as String] = true
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? DeviceIdentity(rawRepresentation: data)
    }

    private func create() -> DeviceIdentity {
        let identity = DeviceIdentity()
        var attributes = query
        attributes[kSecValueData as String] = identity.rawRepresentation
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemDelete(query as CFDictionary)
        if SecItemAdd(attributes as CFDictionary, nil) != errSecSuccess {
            // Unsigned builds (CI, simulator scripts) have no Keychain; a new key each launch would undo every pairing.
            UserDefaults.standard.set(identity.rawRepresentation, forKey: fallbackKey)
        }
        return identity
    }

    private let fallbackKey = "deviceIdentityFallback"

    private func loadFallback() -> DeviceIdentity? {
        UserDefaults.standard.data(forKey: fallbackKey).flatMap { try? DeviceIdentity(rawRepresentation: $0) }
    }
}

nonisolated final class InMemoryIdentityStore: IdentityStoreProtocol {
    private let stored = DeviceIdentity()
    func identity() -> DeviceIdentity { stored }
}
