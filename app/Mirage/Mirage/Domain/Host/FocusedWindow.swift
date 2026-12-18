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
        guard let app = NSWorkspace.shared.frontmostApplication else { throw MoveError.noWindow }
        var value: CFTypeRef?
        let element = AXUIElementCreateApplication(app.processIdentifier)
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { throw MoveError.noWindow }
        // Safe: the type ID was just checked.
        let window = value as! AXUIElement // swiftlint:disable:this force_cast
        guard let frame = visibleFrame(of: display) else { throw MoveError.displayNotReady }
        // Moved first so the size isn't clamped to the old display, then placed again once it fits.
        guard set(frame.origin, kAXPositionAttribute, of: window), set(frame.size, kAXSizeAttribute, of: window) else {
            throw MoveError.refused
        }
        _ = set(frame.origin, kAXPositionAttribute, of: window)
    }

    /// The display's area below its menu bar, in the top-left coordinates the Accessibility API uses.
    private static func visibleFrame(of display: CGDirectDisplayID) -> CGRect? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let screen = NSScreen.screens.first(where: { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == display }),
              let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }
        let visible = screen.visibleFrame
        return CGRect(x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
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
