// Pairing/WakeOnLAN.swift
// MirageKit

import Foundation

public nonisolated enum WakeOnLAN {
    /// Six 0xFF bytes, then the MAC address 16 times; sent as a UDP broadcast to port 9.
    public static func magicPacket(macAddress: String) -> Data? {
        let parts = macAddress.split(whereSeparator: { $0 == ":" || $0 == "-" })
        let bytes = parts.compactMap { UInt8($0, radix: 16) }
        guard parts.count == 6, bytes.count == 6 else { return nil }
        return Data(repeating: 0xFF, count: 6) + Data((0..<16).flatMap { _ in bytes })
    }
}
