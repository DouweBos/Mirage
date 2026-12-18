// Streaming/DisplayArrangement.swift
// MirageKit

import Foundation

/// How the Mac's displays sit next to each other, for following its pointer from one to the next.
public nonisolated enum DisplayArrangement {
    public enum Edge: Sendable {
        case left, right, top, bottom
    }

    /// The display under a global point, with the point normalized to it.
    public static func locate(x: Double, y: Double, in displays: [DisplayInfo]) -> PointerPosition? {
        for display in displays {
            guard let frame = display.frame, frame.width > 0, frame.height > 0,
                  x >= frame.x, x < frame.maxX, y >= frame.y, y < frame.maxY else { continue }
            return PointerPosition(display: display.id, x: (x - frame.x) / frame.width, y: (y - frame.y) / frame.height)
        }
        return nil
    }

    /// Where the pointer lands when it leaves `display` across `edge` at `position` (0...1 along that edge):
    /// the display touching that edge there, or nil at the outer edge of the arrangement.
    public static func crossing(from display: DisplayInfo, edge: Edge, at position: Double,
                                in displays: [DisplayInfo]) -> PointerPosition? {
        guard let frame = display.frame else { return nil }
        let along = min(max(position, 0), 1)
        // A point just past the edge, in global coordinates.
        let nudge = 1.0
        let point: (x: Double, y: Double) = switch edge {
        case .left: (frame.x - nudge, frame.y + along * frame.height)
        case .right: (frame.maxX + nudge, frame.y + along * frame.height)
        case .top: (frame.x + along * frame.width, frame.y - nudge)
        case .bottom: (frame.x + along * frame.width, frame.maxY + nudge)
        }
        let others = displays.filter { $0.id != display.id }
        guard var landing = locate(x: point.x, y: point.y, in: others) else { return nil }
        // Enter just inside the new display, not on its far side of the nudge.
        switch edge {
        case .left: landing.x = min(landing.x, 0.995)
        case .right: landing.x = max(landing.x, 0.005)
        case .top: landing.y = min(landing.y, 0.995)
        case .bottom: landing.y = max(landing.y, 0.005)
        }
        return landing
    }
}
