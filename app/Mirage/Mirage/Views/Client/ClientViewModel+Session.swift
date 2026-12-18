// Views/Client/ClientViewModel+Session.swift
// Mirage
//
// Each Mac remembers the displays it was showing, its split and its zooms, so reconnecting picks up where it left off.

import Foundation
import MirageKit

struct RememberedSession: Codable, Equatable {
    var selected: UInt32?
    var split: UInt32?
    var focused: UInt32?
    var showsAll = false
    var zooms: [UInt32: Double] = [:]
}

extension ClientViewModel {
    func rememberSession(of hostID: String) {
        var sessions = rememberedSessions
        sessions[hostID] = RememberedSession(selected: selectedDisplayID, split: splitDisplayID, focused: focusedDisplayID,
                                             showsAll: showsAllDisplays, zooms: displayZooms)
        if let data = try? JSONEncoder().encode(sessions) { defaults.set(data, forKey: MiragePreferences.Key.sessions) }
    }

    /// Only displays the Mac still has come back; the rest fall to the defaults.
    func restoreSession(of hostID: String) {
        guard let saved = rememberedSessions[hostID] else { return }
        let exists = { (id: UInt32?) in id.map { id in self.displays.contains { $0.id == id } } ?? false }
        if exists(saved.selected) { selectedDisplayID = saved.selected }
        splitDisplayID = exists(saved.split) && saved.split != selectedDisplayID ? saved.split : nil
        focusedDisplayID = [selectedDisplayID, splitDisplayID].contains(saved.focused) ? saved.focused : nil
        showsAllDisplays = saved.showsAll && splitDisplayID == nil
        displayZooms = saved.zooms.filter { exists($0.key) }
    }

    func forgetSession(of hostID: String) {
        var sessions = rememberedSessions
        sessions[hostID] = nil
        if let data = try? JSONEncoder().encode(sessions) { defaults.set(data, forKey: MiragePreferences.Key.sessions) }
    }

    private var rememberedSessions: [String: RememberedSession] {
        defaults.data(forKey: MiragePreferences.Key.sessions)
            .flatMap { try? JSONDecoder().decode([String: RememberedSession].self, from: $0) } ?? [:]
    }
}
