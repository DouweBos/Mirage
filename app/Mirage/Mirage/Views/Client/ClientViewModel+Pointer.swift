// Views/Client/ClientViewModel+Pointer.swift
// Mirage
//
// Following the Mac's pointer: the stage shows whichever display it's on, and zoomed-in views pan after it.

import Foundation
import MirageKit

extension ClientViewModel {
    /// The Mac reported its pointer, moved from here or at the Mac itself.
    func followMacPointer(_ position: PointerPosition) {
        // Moved from here a moment ago onto another display: this report was sent before that and is stale.
        if let driven = drivenPointer, driven.display != position.display, ContinuousClock.now - driven.at < .milliseconds(500) {
            return
        }
        macPointer = position
        guard isConnected, !showsAllDisplays, position.display != activeDisplayID,
              displays.contains(where: { $0.id == position.display }) else { return }
        pickDisplay(position.display, bringsPointer: false)
    }

    /// Pushing the pointer past a display's edge carries it onto the display beside it, as on the Mac.
    /// Returns whether there was a display there.
    @discardableResult
    func crossEdge(from displayID: UInt32, edge: DisplayArrangement.Edge, at position: Double) -> Bool {
        guard let display = displays.first(where: { $0.id == displayID }),
              let landing = splitDisplay != nil ? paneCrossing(from: displayID, edge: edge, at: position)
                : DisplayArrangement.crossing(from: display, edge: edge, at: position, in: displays) else { return false }
        sendInput(.pointerMove(display: landing.display, x: landing.x, y: landing.y))
        followMacPointer(landing)
        return true
    }

    /// In a split only the panes' own layout counts: the edge facing the other pane leads into it, wherever the Mac has it.
    private func paneCrossing(from displayID: UInt32, edge: DisplayArrangement.Edge, at position: Double) -> PointerPosition? {
        guard let split = splitDisplay?.id, let primary = selectedDisplayID else { return nil }
        let stacked = splitAxis == .stacked
        let along = min(max(position, 0.005), 0.995)
        if displayID == primary, edge == (stacked ? .bottom : .right) {
            return stacked ? PointerPosition(display: split, x: along, y: 0.005) : PointerPosition(display: split, x: 0.005, y: along)
        }
        if displayID == split, edge == (stacked ? .top : .left) {
            return stacked ? PointerPosition(display: primary, x: along, y: 0.995) : PointerPosition(display: primary, x: 0.995, y: along)
        }
        return nil
    }

    /// Moves the Mac's pointer to the middle of a display it isn't on yet.
    func bringPointer(to id: UInt32) {
        guard isConnected, macPointer?.display != id else { return }
        let center = PointerPosition(display: id, x: 0.5, y: 0.5)
        macPointer = center
        sendInput(.pointerMove(display: id, x: center.x, y: center.y))
    }

    /// A pinch ended on a display; `nil` when it came back to fit or fill.
    func rememberZoom(_ scale: Double?, on display: UInt32) {
        displayZooms[display] = scale
    }

    func setZoomsToFill(_ fills: Bool) {
        zoomsToFill = fills
        // Every display goes back to the new resting zoom.
        displayZooms = [:]
        defaults.set(fills, forKey: MiragePreferences.Key.zoomsToFill)
    }
}
