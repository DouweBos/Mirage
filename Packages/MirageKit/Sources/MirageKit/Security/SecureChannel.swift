// Security/SecureChannel.swift
// MirageKit
//
// Seals every frame after the handshake with ChaCha20-Poly1305. TCP keeps frames in order, so each direction
// counts its own nonces and none travel on the wire; a dropped, replayed or reordered frame fails to open.

import CryptoKit
import Foundation

public nonisolated struct SecureChannel: Sendable {
    private let sendKey: SymmetricKey
    private let receiveKey: SymmetricKey
    private var sendCounter: UInt64 = 0
    private var receiveCounter: UInt64 = 0

    public init(sendKey: SymmetricKey, receiveKey: SymmetricKey) {
        self.sendKey = sendKey
        self.receiveKey = receiveKey
    }

    public mutating func seal(_ frame: Frame) throws -> Frame {
        let box = try ChaChaPoly.seal(frame.payload, using: sendKey, nonce: try Self.nonce(sendCounter),
                                      authenticating: [frame.kind.rawValue])
        sendCounter += 1
        return Frame(kind: frame.kind, payload: Data(box.ciphertext) + Data(box.tag))
    }

    public mutating func open(_ frame: Frame) throws -> Frame {
        guard frame.payload.count >= 16 else { throw MirageError.corruptStream }
        let tagStart = frame.payload.endIndex - 16
        let box = try ChaChaPoly.SealedBox(nonce: try Self.nonce(receiveCounter), ciphertext: frame.payload[..<tagStart],
                                           tag: frame.payload[tagStart...])
        let plain: Data
        do {
            plain = try ChaChaPoly.open(box, using: receiveKey, authenticating: [frame.kind.rawValue])
        } catch {
            throw MirageError.handshakeFailed
        }
        receiveCounter += 1
        return Frame(kind: frame.kind, payload: Data(plain))
    }

    private static func nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        var bytes = Data(count: 4)
        withUnsafeBytes(of: counter.bigEndian) { bytes.append(contentsOf: $0) }
        return try ChaChaPoly.Nonce(data: bytes)
    }
}
