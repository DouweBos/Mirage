// Streaming/ByteCoding.swift
// MirageKit
//
// Big-endian binary writing and reading for the media packets, which are too hot for JSON.

import Foundation

nonisolated struct ByteWriter {
    private(set) var data = Data()

    init(capacity: Int = 0) { data.reserveCapacity(capacity) }

    mutating func write<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func write(_ bytes: Data) { data.append(bytes) }
}

nonisolated struct ByteReader {
    private let data: Data
    private var offset: Int

    init(_ data: Data) {
        self.data = data
        offset = data.startIndex
    }

    var remaining: Int { data.endIndex - offset }

    mutating func read<T: FixedWidthInteger>(_: T.Type = T.self) throws -> T {
        let size = MemoryLayout<T>.size
        guard remaining >= size else { throw MirageError.corruptStream }
        let value = data[offset..<(offset + size)].reduce(T.zero) { $0 << 8 | T($1) }
        offset += size
        return value
    }

    mutating func read(count: Int) throws -> Data {
        guard count >= 0, remaining >= count else { throw MirageError.corruptStream }
        defer { offset += count }
        return Data(data[offset..<(offset + count)])
    }

    mutating func readRest() -> Data {
        defer { offset = data.endIndex }
        return Data(data[offset...])
    }
}
