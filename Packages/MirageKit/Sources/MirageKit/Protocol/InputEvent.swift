// Protocol/InputEvent.swift
// MirageKit

import Foundation

/// Input the client sends; coordinates are normalized to the streamed display (0...1).
public nonisolated enum InputEvent: Codable, Hashable, Sendable {
    public enum MouseButton: String, Codable, Sendable { case left, right, middle }

    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static let shift = Modifiers(rawValue: 1 << 0)
        public static let control = Modifiers(rawValue: 1 << 1)
        public static let option = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
        public static let function = Modifiers(rawValue: 1 << 4)
    }

    case pointerMove(x: Double, y: Double)
    case button(MouseButton, isDown: Bool, x: Double, y: Double)
    /// Deltas in points; `isMomentum` marks the trackpad's coasting phase so the host can mirror it.
    case scroll(dx: Double, dy: Double, isMomentum: Bool)
    case magnify(scale: Double, x: Double, y: Double)
    /// `keyCode` is the Mac virtual key code, so Cmd-Tab and friends reach the host unchanged.
    case key(keyCode: UInt16, isDown: Bool, modifiers: Modifiers)
}
