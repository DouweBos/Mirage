// Protocol/InputEvent.swift
// MirageKit

import Foundation

/// Input the client sends. Pointer coordinates are normalized to the display they point at (0...1).
public nonisolated enum InputEvent: Codable, Hashable, Sendable {
    public enum MouseButton: String, Codable, Sendable { case left, right, middle }

    /// Mirrors macOS's scroll phases, so apps on the Mac scroll with their own rubber-banding and momentum.
    public enum ScrollPhase: String, Codable, Sendable {
        case began, changed, ended, momentumBegan, momentum, momentumEnded
        /// A mouse wheel's notched scroll, without phases.
        case discrete
    }

    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static let shift = Modifiers(rawValue: 1 << 0)
        public static let control = Modifiers(rawValue: 1 << 1)
        public static let option = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
        public static let function = Modifiers(rawValue: 1 << 4)
        public static let capsLock = Modifiers(rawValue: 1 << 5)
    }

    case pointerMove(display: UInt32, x: Double, y: Double)
    case button(MouseButton, isDown: Bool, display: UInt32, x: Double, y: Double)
    /// Deltas in points at the pointer's position.
    case scroll(dx: Double, dy: Double, phase: ScrollPhase)
    /// `keyCode` is the Mac virtual key code, so Cmd-Q and friends reach the host unchanged.
    case key(keyCode: UInt16, isDown: Bool, modifiers: Modifiers)
    /// Text from the on-screen keyboard, typed as is whatever the Mac's layout.
    case text(String)
    /// The client lost focus: let go of every held key and button.
    case releaseAll
}
