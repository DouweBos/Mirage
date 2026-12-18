// Views/Client/ClientViewModel+Split.swift
// Mirage
//
// Two displays at once, beside or above each other; each pane is live and takes its own input.

import Foundation
import MirageKit

enum SplitAxis: String, CaseIterable {
    case sideBySide, stacked
}

extension ClientViewModel {
    var splitDisplay: DisplayInfo? {
        guard let id = splitDisplayID, id != selectedDisplayID else { return nil }
        return displays.first { $0.id == id }
    }

    /// Splits with the next display after the selected one, or goes back to one display.
    func toggleSplit() {
        guard isConnected, displays.count > 1 else { return }
        if splitDisplay != nil {
            endSplit()
            return
        }
        let index = displays.firstIndex { $0.id == selectedDisplayID } ?? 0
        showSplit(with: displays[(index + 1) % displays.count].id)
    }

    func showSplit(with id: UInt32) {
        guard id != selectedDisplayID, displays.contains(where: { $0.id == id }) else { return }
        splitDisplayID = id
        showsAllDisplays = false
        updateSubscriptions()
    }

    func endSplit() {
        // The pane being worked in stays.
        if let focused = focusedDisplayID, focused == splitDisplayID { selectedDisplayID = focused }
        splitDisplayID = nil
        updateSubscriptions()
    }

    func setSplitAxis(_ axis: SplitAxis) {
        splitAxis = axis
        defaults.set(axis.rawValue, forKey: MiragePreferences.Key.splitAxis)
    }

    /// From the island's switcher: in a split, puts the display in the pane being worked in, or focuses it if shown.
    func pickDisplay(_ id: UInt32) {
        pickDisplay(id, bringsPointer: true)
    }

    func pickDisplay(_ id: UInt32, bringsPointer: Bool) {
        guard let split = splitDisplayID, splitDisplay != nil else { return selectDisplay(id, bringsPointer: bringsPointer) }
        if bringsPointer { bringPointer(to: id) }
        if id == selectedDisplayID || id == split { return focusDisplay(id) }
        if focusedDisplayID == split { splitDisplayID = id } else { selectedDisplayID = id }
        focusedDisplayID = id
        updateSubscriptions()
    }

    /// The pane last touched takes the keyboard.
    func focusDisplay(_ id: UInt32) {
        focusedDisplayID = id
    }

    var activeDisplayID: UInt32? {
        if splitDisplay != nil, let focused = focusedDisplayID { return focused }
        return selectedDisplayID
    }

    /// Each pane of a split gets half the screen's pixels, along the split.
    func mainStreamBox(_ profile: ClientInfo) -> (Int, Int) {
        guard splitDisplay != nil else { return (profile.screenPixelWidth, profile.screenPixelHeight) }
        let long = max(profile.screenPixelWidth, profile.screenPixelHeight)
        let short = min(profile.screenPixelWidth, profile.screenPixelHeight)
        return splitAxis == .sideBySide ? (long / 2, short) : (long, short / 2)
    }
}
