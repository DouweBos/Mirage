// FileReceiverTests.swift
// MirageTests

#if os(macOS)
import Foundation
import MirageKit
import Testing
@testable import Mirage

struct FileReceiverTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FileReceiverTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func savesAFileSentInPiecesNextToOneWithTheSameName() throws {
        let folder = try folder()
        try Data("old".utf8).write(to: folder.appendingPathComponent("notes.txt"))
        let receiver = FileReceiver(folder: folder)
        let id = UUID()
        #expect(try receiver.receive(FileChunk(transfer: id, name: "notes.txt", offset: 0, totalSize: 11, data: Data("hello ".utf8))) == nil)
        let saved = try #require(try receiver.receive(FileChunk(transfer: id, name: "notes.txt", offset: 6, totalSize: 11,
                                                                 data: Data("world".utf8))))
        #expect(saved.lastPathComponent == "notes 2.txt")
        #expect(try String(contentsOf: saved, encoding: .utf8) == "hello world")
        // Nothing half-written is left behind.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["notes 2.txt", "notes.txt"])
    }

    @Test func aPieceOutOfOrderDropsTheTransferOnce() throws {
        let folder = try folder()
        let receiver = FileReceiver(folder: folder)
        let id = UUID()
        _ = try receiver.receive(FileChunk(transfer: id, name: "a.bin", offset: 0, totalSize: 10, data: Data(count: 4)))
        #expect(throws: (any Error).self) {
            try receiver.receive(FileChunk(transfer: id, name: "a.bin", offset: 8, totalSize: 10, data: Data(count: 2)))
        }
        #expect(try receiver.receive(FileChunk(transfer: id, name: "a.bin", offset: 4, totalSize: 10, data: Data(count: 6))) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func keepsOnlyAPlainFileName() {
        #expect(FileReceiver.safeName("../../etc/passwd") == "passwd")
        #expect(FileReceiver.safeName(".hidden") == "hidden")
        #expect(FileReceiver.safeName("") == "Dropped File")
    }
}
#endif
