// Domain/SystemDisplayProvider.swift
// Mirage

#if os(macOS)
import AppKit
import CoreGraphics
import MirageKit

/// The Mac's active displays from CoreGraphics, named as System Settings names them.
final class SystemDisplayProvider: DisplayProviderProtocol {
    func displayUpdates() -> AsyncStream<[DisplayInfo]> {
        AsyncStream { continuation in
            var last = Self.currentDisplays()
            continuation.yield(last)
            var settle: Task<Void, Never>?
            let observer = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    last = Self.currentDisplays()
                    continuation.yield(last)
                    // A new virtual display is moved into its remembered place after it appears, without another notice.
                    settle?.cancel()
                    settle = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled else { return }
                        let settled = Self.currentDisplays()
                        if settled != last { last = settled; continuation.yield(settled) }
                    }
                }
            }
            continuation.onTermination = { _ in
                NotificationCenter.default.removeObserver(observer)
                Task { @MainActor in settle?.cancel() }
            }
        }
    }

    static func currentDisplays() -> [DisplayInfo] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.map { id in
            let mode = CGDisplayCopyDisplayMode(id)
            let refreshRate = Int((mode?.refreshRate ?? 0).rounded())
            return DisplayInfo(
                id: id,
                name: screenName(for: id) ?? "Display \(id)",
                pixelWidth: mode?.pixelWidth ?? CGDisplayPixelsWide(id),
                pixelHeight: mode?.pixelHeight ?? CGDisplayPixelsHigh(id),
                // Built-in panels report 0 Hz.
                refreshRate: refreshRate > 0 ? refreshRate : 60,
                isMain: CGDisplayIsMain(id) != 0,
                isVirtual: VirtualDisplayManager.isVirtual(id),
                frame: DisplayFrame(CGDisplayBounds(id))
            )
        }
    }

    private static func screenName(for id: CGDirectDisplayID) -> String? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }?.localizedName
    }
}
extension DisplayFrame {
    /// CoreGraphics' global display space already has its origin at the main display's top left, y down.
    init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }
}
#endif
