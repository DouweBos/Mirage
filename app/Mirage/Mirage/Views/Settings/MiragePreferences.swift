// Views/Settings/MiragePreferences.swift
// Mirage
//
// UserDefaults keys and typed accessors for every app preference.

import Foundation

enum MiragePreferences {
    nonisolated enum Key {
        static let appearance = "appearance"
        static let trustedHostIDs = "trustedHostIDs"
    }
}
