// Views/Client/Shortcuts/MirageShortcuts.swift
// Mirage
//
// Siri and Shortcuts actions for the client: "Connect to my Mac" and "Wake my Mac".

#if os(iOS)
import AppIntents
import MirageKit

struct MacEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mac"
    static let defaultQuery = MacQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: "desktopcomputer"))
    }
}

/// Macs this device paired with; unpaired ones can't be connected to without their code.
struct MacQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [MacEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [MacEntity] {
        let hosts = ClientAppDelegate.current?.client.connection.pairedHosts ?? []
        return hosts.map { MacEntity(id: $0.id, name: $0.name) }
    }
}

struct ConnectToMacIntent: AppIntent {
    static let title: LocalizedStringResource = "Connect to Mac"
    static let description = IntentDescription("Opens Mirage and connects to a Mac, waking it first if it's asleep.")
    static let openAppWhenRun = true

    @Parameter(title: "Mac", description: "Leave empty for the Mac you used last.")
    var mac: MacEntity?

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let client = ClientAppDelegate.current?.client, client.shortcutHost(id: mac?.id) != nil else {
            throw ShortcutError.noPairedMac
        }
        // Connecting waits on the network; the intent returns once the app is up.
        Task { await client.connectFromShortcut(hostID: mac?.id) }
        return .result()
    }
}

struct WakeMacIntent: AppIntent {
    static let title: LocalizedStringResource = "Wake Mac"
    static let description = IntentDescription("Sends a wake-up to a Mac on this network without opening Mirage.")

    @Parameter(title: "Mac", description: "Leave empty for the Mac you used last.")
    var mac: MacEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let host = ClientAppDelegate.current?.client.wakeFromShortcut(hostID: mac?.id) else { throw ShortcutError.noPairedMac }
        return .result(dialog: "Sent a wake-up to \(host.name).")
    }
}

enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case noPairedMac

    var localizedStringResource: LocalizedStringResource {
        "Pair a Mac in Mirage first."
    }
}

struct MirageShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ConnectToMacIntent(), phrases: [
            "Connect to my Mac with \(.applicationName)",
            "Open my Mac in \(.applicationName)"
        ], shortTitle: "Connect to Mac", systemImageName: "desktopcomputer")
        AppShortcut(intent: WakeMacIntent(), phrases: [
            "Wake my Mac with \(.applicationName)",
            "Wake up my Mac in \(.applicationName)"
        ], shortTitle: "Wake Mac", systemImageName: "power")
    }
}
#endif
