// Domain/Client/OutgoingFile.swift
// Mirage
//
// A dropped or picked file is only readable for a moment, so it's copied aside until it has been sent.

import Foundation

enum OutgoingFile {
    private static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Outgoing") }

    static func copy(_ url: URL, name: String? = nil) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let holder = folder.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: holder, withIntermediateDirectories: true)
        let destination = holder.appendingPathComponent(name ?? url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    static func discard(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
