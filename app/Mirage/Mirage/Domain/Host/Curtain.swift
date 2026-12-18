// Domain/Host/Curtain.swift
// Mirage
//
// Blacks out the Mac's own monitors while a device works on it, so nobody at the Mac sees the screen.
// Capture reads the picture before the display's gamma, so the stream is unaffected; macOS restores gamma if the app quits.

#if os(macOS)
import CoreGraphics

final class Curtain {
    private var refresh: Task<Void, Never>?
    /// Sessions that asked for it; it stays drawn until the last one lets go.
    private var owners: Set<UUID> = []

    var isDrawn: Bool { refresh != nil }

    func draw(_ drawn: Bool, for owner: UUID) {
        if drawn { owners.insert(owner) } else { owners.remove(owner) }
        guard owners.isEmpty == isDrawn else { return }
        refresh?.cancel()
        refresh = nil
        guard !owners.isEmpty else {
            CGDisplayRestoreColorSyncSettings()
            return
        }
        // Reapplied now and then: plugging in a display or Night Shift resets gamma.
        refresh = Task { @MainActor in
            while !Task.isCancelled {
                Self.blackOut()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private static func blackOut() {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return }
        for id in ids.prefix(Int(count)) where !VirtualDisplayManager.isVirtual(id) {
            CGSetDisplayTransferByFormula(id, 0, 0, 1, 0, 0, 1, 0, 0, 1)
        }
    }
}
#endif
