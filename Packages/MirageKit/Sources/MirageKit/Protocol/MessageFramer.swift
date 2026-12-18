// Protocol/MessageFramer.swift
// MirageKit
//
// Length-prefixed frames over a byte stream: 1 byte kind, 4 bytes big-endian length, then the payload.

import Foundation

public nonisolated struct Frame: Hashable, Sendable {
    public enum Kind: UInt8, Sendable {
        /// Encrypted JSON `WireMessage`.
        case control = 0
        /// Encrypted `VideoPacket`.
        case video = 1
        /// Encrypted `AudioPacket`.
        case audio = 2
        /// Plain `HandshakeMessage`, before keys exist.
        case handshake = 3
    }

    public var kind: Kind
    public var payload: Data

    public init(kind: Kind, payload: Data) {
        self.kind = kind
        self.payload = payload
    }

    public static func control(_ message: WireMessage) throws -> Frame {
        Frame(kind: .control, payload: try JSONEncoder().encode(message))
    }

    public static func handshake(_ data: Data) -> Frame {
        Frame(kind: .handshake, payload: data)
    }

    public func message() throws -> WireMessage {
        guard kind == .control else { throw MirageError.unexpectedFrame }
        return try JSONDecoder().decode(WireMessage.self, from: payload)
    }
}

/// Splits a stream into frames; feed it bytes as they arrive, in any chunking.
public nonisolated struct MessageFramer: Sendable {
    static let headerLength = 5
    /// Larger than any keyframe at 6K; anything bigger means a corrupt stream.
    public static let maxPayloadLength = 32 * 1024 * 1024

    private var buffer = Data()

    public init() {}

    public static func encode(_ frame: Frame) -> Data {
        var data = Data(capacity: headerLength + frame.payload.count)
        data.append(frame.kind.rawValue)
        withUnsafeBytes(of: UInt32(frame.payload.count).bigEndian) { data.append(contentsOf: $0) }
        data.append(frame.payload)
        return data
    }

    /// Appends `bytes` and returns every frame now complete.
    public mutating func append(_ bytes: Data) throws -> [Frame] {
        buffer.append(bytes)
        var frames: [Frame] = []
        while buffer.count >= Self.headerLength {
            let start = buffer.startIndex
            guard let kind = Frame.Kind(rawValue: buffer[start]) else { throw MirageError.corruptStream }
            let length = buffer[(start + 1)..<(start + Self.headerLength)].reduce(0) { $0 << 8 | Int($1) }
            guard length <= Self.maxPayloadLength else { throw MirageError.corruptStream }
            guard buffer.count >= Self.headerLength + length else { break }
            let payloadStart = start + Self.headerLength
            frames.append(Frame(kind: kind, payload: Data(buffer[payloadStart..<(payloadStart + length)])))
            buffer.removeSubrange(start..<(payloadStart + length))
        }
        return frames
    }
}
