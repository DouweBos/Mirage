// Commands/MirageAction.swift
// Mirage
//
// App-wide actions that menus, shortcuts and `-MirageAction` dispatch through the view models' `handle(_:)`.

import Foundation

enum MirageAction: String, CaseIterable {
    // Host (macOS)
    case regeneratePairingCode
    // Client (iPhone and iPad)
    case connectFirstHost
    case nextDisplay
    case previousDisplay
    case toggleAllDisplays
    case disconnect
}
