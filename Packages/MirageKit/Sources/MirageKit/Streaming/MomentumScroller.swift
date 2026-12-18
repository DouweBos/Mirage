// Streaming/MomentumScroller.swift
// MirageKit
//
// The coasting after a trackpad flick. iPadOS stops reporting a scroll when the fingers lift, so the client
// continues it with the same decay macOS uses.

import Foundation

public nonisolated struct MomentumScroller: Sendable {
    /// Velocity left after one second; macOS's feel is close to this.
    public static let decayPerSecond = 0.0036
    public static let stopSpeed = 12.0

    public private(set) var velocityX: Double
    public private(set) var velocityY: Double

    /// Velocity in points per second at release.
    public init(velocityX: Double, velocityY: Double) {
        self.velocityX = velocityX
        self.velocityY = velocityY
    }

    public var isFinished: Bool { hypot(velocityX, velocityY) < Self.stopSpeed }

    /// The distance to scroll over the next `interval` seconds, or nil once it has come to rest.
    public mutating func step(interval: Double) -> (dx: Double, dy: Double)? {
        guard !isFinished, interval > 0 else { return nil }
        let decay = pow(Self.decayPerSecond, interval)
        // Distance is the integral of v·decay^t over the interval.
        let factor = (decay - 1) / log(Self.decayPerSecond)
        let delta = (velocityX * factor, velocityY * factor)
        velocityX *= decay
        velocityY *= decay
        return delta
    }
}
