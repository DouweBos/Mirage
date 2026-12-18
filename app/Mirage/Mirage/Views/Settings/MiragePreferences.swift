// Views/Settings/MiragePreferences.swift
// Mirage
//
// UserDefaults keys and typed accessors for every app preference.

import Foundation

enum MiragePreferences {
    nonisolated enum Key {
        static let appearance = "appearance"
        static let receivesBetaUpdates = "receivesBetaUpdates"
        /// Macs this iPhone or iPad paired with.
        static let pairedHosts = "pairedHosts"
        /// iPhones and iPads this Mac paired with.
        static let trustedClients = "trustedClients"
        static let lastHostID = "lastHostID"
        /// What each Mac was showing when its last session ended.
        static let sessions = "sessions"
        static let streamsAudio = "streamsAudio"
        static let usesTouchMode = "usesTouchMode"
        static let matchesDeviceResolution = "matchesDeviceResolution"
        static let followsFocus = "followsFocus"
        static let hidesMacScreen = "hidesMacScreen"
        static let splitAxis = "splitAxis"
        static let zoomsToFill = "zoomsToFill"
        static let showsStats = "showsStats"
    }

    /// Whether Sparkle offers beta builds on top of stable ones.
    nonisolated static var receivesBetaUpdates: Bool {
        UserDefaults.standard.bool(forKey: Key.receivesBetaUpdates)
    }
}
