// Pairing/PairingThrottle.swift
// MirageKit

import Foundation

/// Limits pairing attempts, so guessing the 6-digit code from another device takes years, not hours.
public nonisolated struct PairingThrottle: Sendable {
    public var maxAttempts: Int
    public var window: TimeInterval
    private var attempts: [Date] = []

    public init(maxAttempts: Int = 5, window: TimeInterval = 300) {
        self.maxAttempts = maxAttempts
        self.window = window
    }

    public mutating func allowsAttempt(at date: Date = Date()) -> Bool {
        attempts.removeAll { date.timeIntervalSince($0) > window }
        guard attempts.count < maxAttempts else { return false }
        attempts.append(date)
        return true
    }
}
