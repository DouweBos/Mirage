// Pairing/PairingExchange.swift
// MirageKit
//
// Runs `PasskeyProof`'s rounds as wire messages, one state machine per side.

import Foundation

public nonisolated struct ClientPairing: Sendable {
    private let proof: PasskeyProof
    private var round = 0
    private var peerCommitment: Data?

    public init(code: PairingCode, sessionID: Data) {
        proof = PasskeyProof(role: .client, code: code, sessionID: sessionID)
    }

    public func start() -> WireMessage {
        .pairCommit(round: 0, commitment: proof.commitment(round: 0))
    }

    /// Returns what to send next; `isComplete` once the Mac has proven every digit.
    public mutating func receive(_ message: WireMessage) throws -> (replies: [WireMessage], isComplete: Bool) {
        switch message {
        case let .pairCommit(round, commitment) where round == self.round && peerCommitment == nil:
            peerCommitment = commitment
            return ([.pairReveal(round: round, nonce: proof.nonce(round: round))], false)
        case let .pairReveal(round, nonce) where round == self.round:
            guard let peerCommitment, proof.verifyPeer(round: round, commitment: peerCommitment, nonce: nonce) else {
                throw MirageError.pairingRejected
            }
            self.peerCommitment = nil
            self.round += 1
            if self.round == proof.roundCount { return ([.pairConfirm], true) }
            return ([.pairCommit(round: self.round, commitment: proof.commitment(round: self.round))], false)
        default:
            throw MirageError.pairingRejected
        }
    }
}

public nonisolated struct HostPairing: Sendable {
    private let proof: PasskeyProof
    private var round = 0
    private var peerCommitment: Data?

    public init(code: PairingCode, sessionID: Data) {
        proof = PasskeyProof(role: .host, code: code, sessionID: sessionID)
    }

    /// Returns what to send next; `isComplete` once the client has proven every digit and confirmed.
    public mutating func receive(_ message: WireMessage) throws -> (replies: [WireMessage], isComplete: Bool) {
        switch message {
        case let .pairCommit(round, commitment) where round == self.round && peerCommitment == nil:
            peerCommitment = commitment
            return ([.pairCommit(round: round, commitment: proof.commitment(round: round))], false)
        case let .pairReveal(round, nonce) where round == self.round:
            // Check before revealing, so a guessing client learns nothing about this digit.
            guard let peerCommitment, proof.verifyPeer(round: round, commitment: peerCommitment, nonce: nonce) else {
                throw MirageError.pairingRejected
            }
            self.peerCommitment = nil
            self.round += 1
            return ([.pairReveal(round: round, nonce: proof.nonce(round: round))], false)
        case .pairConfirm where round == proof.roundCount:
            return ([], true)
        default:
            throw MirageError.pairingRejected
        }
    }
}
