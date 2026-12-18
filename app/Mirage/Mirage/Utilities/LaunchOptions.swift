// Utilities/LaunchOptions.swift
// Mirage
//
// Dev launch flags (`-MirageMockHost YES`, ...) so agents and UI tests can drive the app headlessly.

import Foundation
import MirageKit

enum LaunchOptions {
    private static var defaults: UserDefaults { .standard }

    /// `-MirageMockHost YES`: the client finds fixture Macs and the host shows fixture displays; no network.
    static var usesMockHost: Bool { defaults.bool(forKey: "MirageMockHost") }

    /// `-MirageAction <MirageAction rawValue>` runs an action once the app has started.
    static var action: MirageAction? { defaults.string(forKey: "MirageAction").flatMap(MirageAction.init(rawValue:)) }

    /// `-MirageAppearance dark|light` forces an appearance.
    static var appearance: AppAppearance? { defaults.string(forKey: "MirageAppearance").flatMap(AppAppearance.init(rawValue:)) }

    /// `-MirageHostWindow YES` (macOS) shows the menu bar item's content in a window.
    static var showsHostWindow: Bool { defaults.bool(forKey: "MirageHostWindow") }

    /// `-MirageTestPattern YES` (macOS): streams moving bars instead of the screen; needs no Screen Recording access.
    static var usesTestPattern: Bool { defaults.bool(forKey: "MirageTestPattern") }

    /// `-MirageDryRunInput YES` (macOS): logs the client's input instead of moving this Mac's pointer.
    static var usesDryRunInput: Bool { defaults.bool(forKey: "MirageDryRunInput") }

    /// `-MiragePairingCode 123456`: the host shows this code and the client submits it by itself, so the
    /// pairing flow runs end to end in automation. Never set in a release.
    static var pairingCode: PairingCode? { defaults.string(forKey: "MiragePairingCode").flatMap(PairingCode.init) }
}
