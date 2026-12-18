// PairingExchangeTests.swift
// MirageKitTests

import Foundation
import Testing
@testable import MirageKit

struct PairingExchangeTests {
    private let session = Data(repeating: 7, count: 16)
    private let code = PairingCode("482913")!

    /// Plays both sides until neither has anything left to send; returns whether each completed.
    private func run(client: inout ClientPairing, host: inout HostPairing) throws -> (client: Bool, host: Bool) {
        var toHost = [client.start()], toClient: [WireMessage] = []
        var clientDone = false, hostDone = false
        while !toHost.isEmpty || !toClient.isEmpty {
            for message in toHost {
                let (replies, done) = try host.receive(message)
                toClient += replies
                hostDone = hostDone || done
            }
            toHost = []
            for message in toClient {
                let (replies, done) = try client.receive(message)
                toHost += replies
                clientDone = clientDone || done
            }
            toClient = []
        }
        return (clientDone, hostDone)
    }

    @Test func theSameCodeCompletesBothSides() throws {
        var client = ClientPairing(code: code, sessionID: session)
        var host = HostPairing(code: code, sessionID: session)
        let result = try run(client: &client, host: &host)
        #expect(result.client && result.host)
    }

    @Test func aWrongDigitFailsAtTheHostBeforeItReveals() throws {
        var client = ClientPairing(code: PairingCode("482914")!, sessionID: session)
        var host = HostPairing(code: code, sessionID: session)
        #expect(throws: MirageError.pairingRejected) { try run(client: &client, host: &host) }
    }

    @Test func anImpostorHostFailsAtTheClient() throws {
        // An impostor doesn't check the client's digits; it commits to a guess and reveals anyway.
        let impostor = PasskeyProof(role: .host, code: PairingCode("182913")!, sessionID: session)
        var client = ClientPairing(code: code, sessionID: session)
        _ = try client.receive(.pairCommit(round: 0, commitment: impostor.commitment(round: 0)))
        #expect(throws: MirageError.pairingRejected) { try client.receive(.pairReveal(round: 0, nonce: impostor.nonce(round: 0))) }
    }

    @Test func commitmentsFromAnotherSessionDontOpen() {
        let client = PasskeyProof(role: .client, code: code, sessionID: session)
        let host = PasskeyProof(role: .host, code: code, sessionID: Data(repeating: 8, count: 16))
        #expect(!host.verifyPeer(round: 0, commitment: client.commitment(round: 0), nonce: client.nonce(round: 0)))
    }

    @Test func aReflectedCommitmentDoesntOpen() {
        let host = PasskeyProof(role: .host, code: code, sessionID: session)
        #expect(!host.verifyPeer(round: 0, commitment: host.commitment(round: 0), nonce: host.nonce(round: 0)))
    }

    @Test func confirmingEarlyIsRejected() {
        var host = HostPairing(code: code, sessionID: session)
        #expect(throws: MirageError.pairingRejected) { try host.receive(.pairConfirm) }
    }
}
