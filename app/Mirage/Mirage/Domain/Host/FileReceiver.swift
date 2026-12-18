// Domain/Host/FileReceiver.swift
// Mirage
//
// Files dropped on a device, written into the Mac's Downloads piece by piece; half-received ones are removed.

#if os(macOS)
import Foundation
import MirageKit

final class FileReceiver {
    private struct Transfer {
        let handle: FileHandle
        let partial: URL
        let name: String
        var received: UInt64
    }

    private let folder: URL
    private var transfers: [UUID: Transfer] = [:]
    /// Broken transfers: the rest of their pieces are dropped quietly, having been reported once.
    private var failed: Set<UUID> = []

    init(folder: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]) {
        self.folder = folder
    }

    /// Where the file was saved once its last piece is in; nil while more is coming.
    func receive(_ chunk: FileChunk) throws -> URL? {
        guard !failed.contains(chunk.transfer) else { return nil }
        do {
            return try write(chunk)
        } catch {
            cancel(chunk.transfer)
            failed.insert(chunk.transfer)
            throw error
        }
    }

    private func write(_ chunk: FileChunk) throws -> URL? {
        var transfer = try transfers[chunk.transfer] ?? start(chunk)
        transfers[chunk.transfer] = transfer
        // Pieces arrive in order on one connection; anything else means the transfer is broken.
        guard chunk.offset == transfer.received else { throw CocoaError(.fileWriteUnknown) }
        try transfer.handle.write(contentsOf: chunk.data)
        transfer.received += UInt64(chunk.data.count)
        guard chunk.isLast else {
            transfers[chunk.transfer] = transfer
            return nil
        }
        transfers[chunk.transfer] = nil
        defer { try? FileManager.default.removeItem(at: transfer.partial) }
        try transfer.handle.close()
        let destination = Self.unique(Self.safeName(transfer.name), in: folder)
        try FileManager.default.moveItem(at: transfer.partial, to: destination)
        return destination
    }

    func cancelAll() {
        for id in transfers.keys { cancel(id) }
    }

    private func start(_ chunk: FileChunk) throws -> Transfer {
        let partial = folder.appendingPathComponent(".\(chunk.transfer.uuidString).mirage-download")
        guard FileManager.default.createFile(atPath: partial.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        return Transfer(handle: try FileHandle(forWritingTo: partial), partial: partial, name: chunk.name, received: 0)
    }

    private func cancel(_ id: UUID) {
        guard let transfer = transfers.removeValue(forKey: id) else { return }
        try? transfer.handle.close()
        try? FileManager.default.removeItem(at: transfer.partial)
    }

    /// Only a plain file name: no folders, nothing hidden.
    static func safeName(_ name: String) -> String {
        let last = (name as NSString).lastPathComponent.replacingOccurrences(of: ":", with: "-")
        let trimmed = String(last.drop { $0 == "." })
        return trimmed.isEmpty ? "Dropped File" : trimmed
    }

    /// "Notes.txt", then "Notes 2.txt", as Finder does.
    static func unique(_ name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let numbered = "\(base) \(number)"
            candidate = folder.appendingPathComponent(ext.isEmpty ? numbered : "\(numbered).\(ext)")
            number += 1
        }
        return candidate
    }
}
#endif
