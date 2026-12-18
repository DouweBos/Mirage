// Pairing/PairingCode.swift
// MirageKit
//
// The 6-digit code the host shows on first pairing.

import Foundation

public nonisolated struct PairingCode: Hashable, Sendable, CustomStringConvertible {
    public static let length = 6
    public let digits: String

    public init?(_ text: String) {
        let digits = text.filter { !$0.isWhitespace }
        guard digits.count == Self.length, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber) else { return nil }
        self.digits = digits
    }

    public init(value: UInt32) {
        digits = String(format: "%06d", Int(value % 1_000_000))
    }

    public static func random<G: RandomNumberGenerator>(using generator: inout G) -> PairingCode {
        let value = Int.random(in: 0..<1_000_000, using: &generator)
        return PairingCode(String(format: "%06d", value))!
    }

    public static func random() -> PairingCode {
        var generator = SystemRandomNumberGenerator()
        return random(using: &generator)
    }

    /// Compares every digit, so timing doesn't reveal how much of a guess was right.
    public func matches(_ attempt: String) -> Bool {
        guard let other = PairingCode(attempt) else { return false }
        return zip(digits.utf8, other.digits.utf8).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// "123 456", as the host displays it.
    public var description: String {
        "\(digits.prefix(3)) \(digits.suffix(3))"
    }
}
