// MirageError.swift
// MirageKit

import Foundation

public nonisolated enum MirageError: LocalizedError, Equatable, Sendable {
    case corruptStream
    case unexpectedFrame
    case incompatibleVersion(host: Int, client: Int)
    case pairingRejected
    case hostUnreachable(name: String)

    public var errorDescription: String? {
        switch self {
        case .corruptStream:
            "The connection sent data Mirage couldn't read."
        case .unexpectedFrame:
            "The connection sent a frame Mirage didn't expect."
        case let .incompatibleVersion(host, client):
            "This Mac runs a different Mirage version (protocol \(host), this device \(client)). Update both apps."
        case .pairingRejected:
            "That code doesn't match the one on the Mac."
        case let .hostUnreachable(name):
            "Couldn't reach \(name)."
        }
    }
}
