// Domain/Host/FocusedWindow.swift
// Mirage
//
// The Mac's focused window, moved onto a display and sized to fill it, through the Accessibility API.

#if os(macOS)
import AppKit
import ApplicationServices

enum FocusedWindow {
    enum MoveError: Error {
        case noWindow, displayNotReady, refused
    }

    static func move(to display: CGDirectDisplayID) throws {
        guard let window = current() else { throw MoveError.noWindow }
        try move(window, to: display)
    }

    /// Moves the focused window there unless it's already there or isn't an ordinary window (a panel, a full-screen app).
    static func follow(to display: CGDirectDisplayID) {
        guard let window = current(), isStandard(window), !isFullScreen(window),
              let frame = visibleFrame(of: display), let position = point(kAXPositionAttribute, of: window),
              !frame.contains(position) else { return }
        try? move(window, to: display)
    }

    private static func current() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return nil }
        var value: CFTypeRef?
        let element = AXUIElementCreateApplication(app.processIdentifier)
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        // Safe: the type ID was just checked.
        return (value as! AXUIElement) // swiftlint:disable:this force_cast
    }

    private static func move(_ window: AXUIElement, to display: CGDirectDisplayID) throws {
        guard let frame = visibleFrame(of: display) else { throw MoveError.displayNotReady }
        // Moved first so the size isn't clamped to the old display, then placed again once it fits.
        guard set(frame.origin, kAXPositionAttribute, of: window), set(frame.size, kAXSizeAttribute, of: window) else {
            throw MoveError.refused
        }
        _ = set(frame.origin, kAXPositionAttribute, of: window)
    }

    private static func isStandard(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &value) == .success else { return false }
        return value as? String == kAXStandardWindowSubrole
    }

    private static func isFullScreen(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value) == .success else { return false }
        return value as? Bool ?? false
    }

    /// The display's area below its menu bar, in the top-left coordinates the Accessibility API uses.
    private static func visibleFrame(of display: CGDirectDisplayID) -> CGRect? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let screen = NSScreen.screens.first(where: { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == display }),
              let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }
        let visible = screen.visibleFrame
        return CGRect(x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
    }

    private static func point(_ attribute: String, of window: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, attribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        // Safe: the type ID was just checked.
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil // swiftlint:disable:this force_cast
    }

    private static func set(_ point: CGPoint, _ attribute: String, of window: AXUIElement) -> Bool {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return AXUIElementSetAttributeValue(window, attribute as CFString, value) == .success
    }

    private static func set(_ size: CGSize, _ attribute: String, of window: AXUIElement) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return AXUIElementSetAttributeValue(window, attribute as CFString, value) == .success
    }
}
#endif
