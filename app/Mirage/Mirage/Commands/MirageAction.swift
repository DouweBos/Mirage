// Commands/MirageAction.swift
// Mirage
//
// App-wide actions that menus, shortcuts and `-MirageAction` dispatch through the view models' `handle(_:)`.

import Foundation

enum MirageAction: String, CaseIterable {
    // Host (macOS)
    case cancelPairing
    // Client (iPhone and iPad)
    case connectFirstHost
    case nextDisplay
    case previousDisplay
    case toggleAllDisplays
    case toggleSplit
    case toggleZoomToFill
    case moveWindowHere
    /// The host disconnects its client; the client disconnects from its Mac.
    case disconnect
}
