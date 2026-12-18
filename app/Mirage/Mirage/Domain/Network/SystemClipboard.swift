// Domain/Network/SystemClipboard.swift
// Mirage
//
// The system pasteboard on either platform. The Mac's has no change notification that works across apps, so it
// checks the change count twice a second. iOS asks the user before every read, so there it reads only on paste.

import Foundation
import MirageKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

final class SystemClipboard: ClipboardProtocol {
    private var lastChangeCount = -1

    func changes() -> AsyncStream<ClipboardItem> {
        #if os(iOS)
        // Watching would mean reading, and every read shows the "Allow Paste" prompt.
        return AsyncStream { _ in }
        #else
        return AsyncStream { continuation in
            lastChangeCount = Self.changeCount
            let task = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let self, Self.changeCount != lastChangeCount else { continue }
                    lastChangeCount = Self.changeCount
                    if let item = Self.read() { continuation.yield(item) }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        #endif
    }

    func read() -> ClipboardItem? {
        Self.read()
    }

    func write(_ item: ClipboardItem) {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch item {
        case let .text(text): pasteboard.setString(text, forType: .string)
        case let .png(data): pasteboard.setData(data, forType: .png)
        }
        #else
        switch item {
        case let .text(text): UIPasteboard.general.string = text
        case let .png(data): UIPasteboard.general.image = UIImage(data: data)
        }
        #endif
        // What we wrote isn't a new copy to send back.
        lastChangeCount = Self.changeCount
    }

    private static var changeCount: Int {
        #if os(macOS)
        NSPasteboard.general.changeCount
        #else
        UIPasteboard.general.changeCount
        #endif
    }

    private static func read() -> ClipboardItem? {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        if let text = pasteboard.string(forType: .string) { return .text(text) }
        let image = pasteboard.data(forType: .png)
            ?? pasteboard.data(forType: .tiff).flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
        #else
        let pasteboard = UIPasteboard.general
        // Checking first avoids the paste prompt for content Mirage can't send anyway.
        if pasteboard.hasStrings, let text = pasteboard.string { return .text(text) }
        let image = pasteboard.hasImages ? pasteboard.image?.pngData() : nil
        #endif
        guard let image, image.count <= ClipboardItem.maxImageBytes else { return nil }
        return .png(image)
    }
}
