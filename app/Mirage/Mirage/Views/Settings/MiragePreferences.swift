// Views/Settings/MiragePreferences.swift
// Mirage
//
// UserDefaults keys and typed accessors for every app preference.

import Foundation

enum MiragePreferences {
    nonisolated enum Key {
        static let appearance = "appearance"
        static let receivesBetaUpdates = "receivesBetaUpdates"
        static let trustedHostIDs = "trustedHostIDs"
    }

    /// Whether Sparkle offers beta builds on top of stable ones.
    nonisolated static var receivesBetaUpdates: Bool {
        UserDefaults.standard.bool(forKey: Key.receivesBetaUpdates)
    }
}
