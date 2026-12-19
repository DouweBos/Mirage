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
    /// the display touching that edge there, else the nearest part of one touching the edge elsewhere (an iPad can't nudge
    /// along a misaligned edge as the Mac's pointer can), or nil at the outer edge of the arrangement.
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
        guard var landing = locate(x: point.x, y: point.y, in: others) ?? nearest(to: point, beyond: edge, of: frame, in: others)
        else { return nil }
        // Enter just inside the new display, not on its far side of the nudge.
        switch edge {
        case .left: landing.x = min(landing.x, 0.995)
        case .right: landing.x = max(landing.x, 0.005)
        case .top: landing.y = min(landing.y, 0.995)
        case .bottom: landing.y = max(landing.y, 0.005)
        }
        return landing
    }

    /// The closest point of a display that shares part of `edge` with `frame`.
    private static func nearest(to point: (x: Double, y: Double), beyond edge: Edge, of frame: DisplayFrame,
                                in displays: [DisplayInfo]) -> PointerPosition? {
        let tolerance = 2.0
        let isVertical = edge == .left || edge == .right
        let candidates = displays.compactMap { display -> (PointerPosition, Double)? in
            guard let other = display.frame, other.width > 0, other.height > 0 else { return nil }
            let touches = switch edge {
            case .left: abs(other.maxX - frame.x) < tolerance
            case .right: abs(other.x - frame.maxX) < tolerance
            case .top: abs(other.maxY - frame.y) < tolerance
            case .bottom: abs(other.y - frame.maxY) < tolerance
            }
            let overlaps = isVertical ? other.y < frame.maxY && other.maxY > frame.y : other.x < frame.maxX && other.maxX > frame.x
            guard touches, overlaps else { return nil }
            let x = min(max(point.x, other.x), other.maxX - 1)
            let y = min(max(point.y, other.y), other.maxY - 1)
            let position = PointerPosition(display: display.id, x: (x - other.x) / other.width, y: (y - other.y) / other.height)
            return (position, abs(x - point.x) + abs(y - point.y))
        }
        return candidates.min { $0.1 < $1.1 }?.0
    }
}
