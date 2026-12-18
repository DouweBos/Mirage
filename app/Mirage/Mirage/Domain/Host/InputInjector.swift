// Domain/Host/InputInjector.swift
// Mirage
//
// Turns the client's input into real macOS events, so apps see a trackpad, mouse and keyboard.
// Needs Accessibility access; without it macOS drops the events silently.

#if os(macOS)
import AppKit
import CoreGraphics
import MirageKit
import os

nonisolated final class InputInjector: @unchecked Sendable {
    private let lock = NSLock()
    private let source = CGEventSource(stateID: .hidSystemState)
    private let isDryRun: Bool
    private let log = Logger(subsystem: "dev.houwert.mirage", category: "input")
    private var location = CGPoint.zero
    private var heldButtons: Set<InputEvent.MouseButton> = []
    private var heldKeys: Set<UInt16> = []
    private var flags: CGEventFlags = []
    private struct Click {
        var button: InputEvent.MouseButton
        var at: Date
        var location: CGPoint
        var count: Int
    }

    private var lastClick: Click?

    /// `isDryRun` logs instead of posting, for testing against the Mac you're working on.
    init(isDryRun: Bool) {
        self.isDryRun = isDryRun
    }

    func post(_ event: InputEvent) {
        lock.withLock {
            if isDryRun {
                log.debug("input \(String(describing: event), privacy: .public)")
                return
            }
            switch event {
            case let .pointerMove(display, x, y):
                movePointer(display: display, x: x, y: y)
            case let .button(button, isDown, display, x, y):
                location = point(display: display, x: x, y: y)
                postButton(button, isDown: isDown)
            case let .scroll(dx, dy, phase):
                postScroll(dx: dx, dy: dy, phase: phase)
            case let .key(keyCode, isDown, modifiers):
                postKey(keyCode, isDown: isDown, modifiers: modifiers)
            case let .text(text):
                postText(text)
            case .releaseAll:
                releaseHeld()
            }
        }
    }

    func releaseAll() {
        lock.withLock { releaseHeld() }
    }

    // MARK: Pointer

    private func point(display: UInt32, x: Double, y: Double) -> CGPoint {
        let bounds = CGDisplayBounds(display)
        guard !bounds.isEmpty else { return location }
        return CGPoint(x: bounds.minX + bounds.width * min(max(x, 0), 0.9999),
                       y: bounds.minY + bounds.height * min(max(y, 0), 0.9999))
    }

    /// While a button is held the Mac expects drags, not moves.
    private func movePointer(display: UInt32, x: Double, y: Double) {
        location = point(display: display, x: x, y: y)
        let type: CGEventType = if heldButtons.contains(.left) {
            .leftMouseDragged
        } else if heldButtons.contains(.right) {
            .rightMouseDragged
        } else {
            .mouseMoved
        }
        postMouse(type: type, button: heldButtons.contains(.right) ? .right : .left)
    }

    private func postMouse(type: CGEventType, button: CGMouseButton, clickCount: Int = 0) {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: button) else { return }
        event.flags = flags
        if clickCount > 0 { event.setIntegerValueField(.mouseEventClickState, value: Int64(clickCount)) }
        event.post(tap: .cghidEventTap)
    }

    private func postButton(_ button: InputEvent.MouseButton, isDown: Bool) {
        let cgButton: CGMouseButton = switch button {
        case .left: .left
        case .right: .right
        case .middle: .center
        }
        let type: CGEventType = switch (button, isDown) {
        case (.left, true): .leftMouseDown
        case (.left, false): .leftMouseUp
        case (.right, true): .rightMouseDown
        case (.right, false): .rightMouseUp
        case (.middle, true): .otherMouseDown
        case (.middle, false): .otherMouseUp
        }
        if isDown {
            let count = clickCount(for: button)
            heldButtons.insert(button)
            postMouse(type: type, button: cgButton, clickCount: count)
        } else {
            heldButtons.remove(button)
            postMouse(type: type, button: cgButton, clickCount: lastClick?.count ?? 1)
        }
    }

    /// Double and triple clicks are counted here, the way the Mac's own mouse driver does.
    private func clickCount(for button: InputEvent.MouseButton) -> Int {
        let now = Date()
        var count = 1
        if let last = lastClick, last.button == button, now.timeIntervalSince(last.at) < NSEvent.doubleClickInterval,
           hypot(last.location.x - location.x, last.location.y - location.y) < 6 {
            count = last.count % 3 + 1
        }
        lastClick = Click(button: button, at: now, location: location, count: count)
        return count
    }

    private func postScroll(dx: Double, dy: Double, phase: InputEvent.ScrollPhase) {
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                                  wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0) else { return }
        event.location = location
        event.flags = flags
        // Fixed-point deltas keep slow scrolls from rounding to nothing.
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: dy)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: dx)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: dy)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: dx)
        let (scrollPhase, momentumPhase): (Int64, Int64) = switch phase {
        case .began: (1, 0)
        case .changed: (2, 0)
        case .ended: (4, 0)
        case .momentumBegan: (0, 1)
        case .momentum: (0, 2)
        case .momentumEnded: (0, 3)
        case .discrete: (0, 0)
        }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: phase == .discrete ? 0 : 1)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: scrollPhase)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        event.post(tap: .cghidEventTap)
    }

    // MARK: Keyboard

    private func postKey(_ keyCode: UInt16, isDown: Bool, modifiers: InputEvent.Modifiers) {
        if isDown { heldKeys.insert(keyCode) } else { heldKeys.remove(keyCode) }
        flags = Self.flags(for: modifiers)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { return }
        if MacKeyCode.modifier(for: keyCode) != nil { event.type = .flagsChanged }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    /// The on-screen keyboard's text, typed as Unicode so it doesn't depend on the Mac's keyboard layout.
    private func postText(_ text: String) {
        let units = Array(text.utf16)
        for start in stride(from: 0, to: units.count, by: 20) {
            let chunk = Array(units[start..<min(start + 20, units.count)])
            for isDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown) else { continue }
                event.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                event.post(tap: .cghidEventTap)
            }
        }
    }

    private func releaseHeld() {
        for key in heldKeys { postKey(key, isDown: false, modifiers: []) }
        for button in heldButtons { postButton(button, isDown: false) }
        heldKeys = []
        heldButtons = []
        flags = []
    }

    private static func flags(for modifiers: InputEvent.Modifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        if modifiers.contains(.capsLock) { flags.insert(.maskAlphaShift) }
        return flags
    }
}
#endif
