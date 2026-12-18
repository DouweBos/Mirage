// Protocol/WireMessage.swift
// MirageKit
//
// Control messages between host and client. Video and audio travel as their own frame kinds.

import Foundation

public nonisolated enum WireMessage: Codable, Hashable, Sendable {
    /// The first message each side sends.
    case hello(Hello)
    /// The client proves it saw the code the host shows; the host answers `paired` or `pairingRejected`.
    case pairRequest(code: String, clientName: String)
    case paired(token: String)
    case pairingRejected
    case displays([DisplayInfo])
    case selectDisplay(id: UInt32)
    /// Asks the host for a virtual display at the client's exact size.
    case requestVirtualDisplay(pixelWidth: Int, pixelHeight: Int, refreshRate: Int)
    case streamSettings(StreamSettings)
    case input(InputEvent)
    case clipboard(String)
    /// Round-trip probe; the peer echoes `sentAt` back in `pong`.
    case ping(sentAt: Double)
    case pong(sentAt: Double)
    case goodbye

    public struct Hello: Codable, Hashable, Sendable {
        public var protocolVersion: Int
        public var deviceName: String
        /// Set when the client was paired before, so it can skip the code.
        public var trustToken: String?

        public init(protocolVersion: Int = MirageService.protocolVersion, deviceName: String, trustToken: String? = nil) {
            self.protocolVersion = protocolVersion
            self.deviceName = deviceName
            self.trustToken = trustToken
        }
    }
}
