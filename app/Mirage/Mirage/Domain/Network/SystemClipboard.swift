// Domain/Network/SystemClipboard.swift
// Mirage
//
// The system pasteboard on either platform. Neither offers a change notification that works across apps,
// so it checks the change count twice a second, which is cheap and never reads content until it changed.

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
        AsyncStream { continuation in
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
