// Protocol/MirageService.swift
// MirageKit
//
// What host and client agree on before they exchange a byte.

import Foundation

public nonisolated enum MirageService {
    /// The Bonjour service the host advertises and the client browses for.
    public static let bonjourType = "_mirage._tcp"
    /// Bumped on any incompatible change to `WireMessage` or `MessageFramer`.
    public static let protocolVersion = 1
}
