// Pairing/PasskeyProof.swift
// MirageKit
//
// Proves both sides know the code the Mac shows, one digit per round, without sending it. Each side commits to
// its digit before the other reveals, so an impostor or man in the middle must guess every digit (one in a million)
// and learns at most one digit before the round fails. Commitments are bound to the session, so they can't be relayed.

import CryptoKit
import Foundation

public nonisolated struct PasskeyProof: Sendable {
    public enum Role: UInt8, Sendable {
        case client = 0x63
        case host = 0x68

        var peer: Role { self == .client ? .host : .client }
    }

    public let role: Role
    private let digits: [UInt8]
    private let sessionID: Data
    private let nonces: [Data]

    public init(role: Role, code: PairingCode, sessionID: Data) {
        self.role = role
        self.sessionID = sessionID
        digits = code.digits.utf8.map { $0 - UInt8(ascii: "0") }
        nonces = digits.map { _ in Data(SymmetricKey(size: .bits128).withUnsafeBytes { Array($0) }) }
    }

    public var roundCount: Int { digits.count }

    /// Sent first in each round: the client's, then the host's.
    public func commitment(round: Int) -> Data {
        Self.commitment(role: role, round: round, digit: digits[round], nonce: nonces[round], sessionID: sessionID)
    }

    /// Sent once the peer's commitment has arrived: the client reveals first, the host after checking it.
    public func nonce(round: Int) -> Data {
        nonces[round]
    }

    /// Whether the peer's commitment opens to this side's digit for the round.
    public func verifyPeer(round: Int, commitment: Data, nonce: Data) -> Bool {
        guard digits.indices.contains(round), nonce.count == 16 else { return false }
        let expected = Self.commitment(role: role.peer, round: round, digit: digits[round], nonce: nonce, sessionID: sessionID)
        return expected.count == commitment.count && zip(expected, commitment).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    static func commitment(role: Role, round: Int, digit: UInt8, nonce: Data, sessionID: Data) -> Data {
        var message = Data([role.rawValue, UInt8(round), digit])
        message.append(nonce)
        return Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: sessionID)))
    }
}
