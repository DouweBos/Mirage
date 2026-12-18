// HandshakeTests.swift
// MirageKitTests

import CryptoKit
import Foundation
import Testing
@testable import MirageKit

struct HandshakeTests {
    private let mac = DeviceIdentity()
    private let iPad = DeviceIdentity()

    /// Runs a full exchange; the trust closures say what each side already knows.
    private func exchange(clientTrusts: @escaping @Sendable (Data) -> Bool = { _ in false },
                          hostTrusts: @escaping @Sendable (Data) -> Bool = { _ in false }) throws
        -> (client: HandshakeResult, host: HandshakeResult) {
        var client = ClientHandshake(identity: iPad, deviceName: "iPad", trustsHostKey: clientTrusts)
        var host = HostHandshake(identity: mac, hostName: "Studio Mac", trustsClientKey: hostTrusts)
        let hostHello = try host.receive(clientHelloData: try client.hello())
        let (reveal, clientResult) = try client.receive(hostHelloData: hostHello)
        return (clientResult, try host.receive(revealData: reveal))
    }

    @Test func newDevicesNeedTheCodeAndAgreeOnIt() throws {
        let (client, host) = try exchange()
        #expect(client.needsPairing && host.needsPairing)
        #expect(client.peerName == "Studio Mac" && host.peerName == "iPad")
        #expect(client.peerIdentityKey == mac.publicKey && host.peerIdentityKey == iPad.publicKey)
        #expect(client.sessionID == host.sessionID)
    }

    @Test func pairedDevicesSkipTheCode() throws {
        let macKey = mac.publicKey, iPadKey = iPad.publicKey
        let (client, host) = try exchange(clientTrusts: { $0 == macKey }, hostTrusts: { $0 == iPadKey })
        #expect(!client.needsPairing && !host.needsPairing)
    }

    @Test func oneSidedTrustStillNeedsTheCode() throws {
        let macKey = mac.publicKey
        let (client, host) = try exchange(clientTrusts: { $0 == macKey })
        #expect(client.needsPairing && host.needsPairing)
    }

    @Test func sealedFramesFlowBothWays() throws {
        let (client, host) = try exchange()
        var clientChannel = client.channel, hostChannel = host.channel
        let ping = try Frame.control(.ping(sentAt: 1))
        let receivedPing = try hostChannel.open(clientChannel.seal(ping))
        #expect(receivedPing == ping)
        let video = Frame(kind: .video, payload: Data(repeating: 3, count: 4096))
        let receivedVideo = try clientChannel.open(hostChannel.seal(video))
        #expect(receivedVideo == video)
    }

    @Test func aChangedRevealIsCaught() throws {
        var client = ClientHandshake(identity: iPad, deviceName: "iPad", trustsHostKey: { _ in false })
        var host = HostHandshake(identity: mac, hostName: "Mac", trustsClientKey: { _ in false })
        let hostHello = try host.receive(clientHelloData: try client.hello())
        _ = try client.receive(hostHelloData: hostHello)
        // A different key than the one committed to.
        let forged = ClientReveal(ephemeralKey: Curve25519.KeyAgreement.PrivateKey().publicKey.rawRepresentation,
                                  nonce: Data(repeating: 1, count: 32), trustsHost: false)
        #expect(throws: MirageError.handshakeFailed) {
            try host.receive(revealData: try HandshakeMessage.clientReveal(forged).encoded())
        }
    }

    @Test func aManInTheMiddleEndsUpInTwoSessions() throws {
        let attacker = DeviceIdentity()
        // The attacker answers the iPad as the Mac and talks to the real Mac as itself.
        var client = ClientHandshake(identity: iPad, deviceName: "iPad", trustsHostKey: { _ in false })
        var fakeHost = HostHandshake(identity: attacker, hostName: "Studio Mac", trustsClientKey: { _ in true })
        var fakeClient = ClientHandshake(identity: attacker, deviceName: "iPad", trustsHostKey: { _ in true })
        var host = HostHandshake(identity: mac, hostName: "Studio Mac", trustsClientKey: { _ in false })

        let toClient = try fakeHost.receive(clientHelloData: try client.hello())
        let (clientReveal, clientSide) = try client.receive(hostHelloData: toClient)
        _ = try fakeHost.receive(revealData: clientReveal)
        let toFakeClient = try host.receive(clientHelloData: try fakeClient.hello())
        let (hostReveal, _) = try fakeClient.receive(hostHelloData: toFakeClient)
        let hostSide = try host.receive(revealData: hostReveal)

        // Pairing proofs bind to the session, so commitments can't be relayed from one to the other.
        #expect(clientSide.sessionID != hostSide.sessionID)
        // Without the Mac's identity key the attacker can't pass as a paired Mac either.
        #expect(throws: MirageError.handshakeFailed) { try deliver(.pairConfirm, from: clientSide, to: hostSide) }
    }

    @Test func aForgedPairedMacCantReadTheSession() throws {
        let macKey = mac.publicKey
        let impostor = DeviceIdentity()
        var client = ClientHandshake(identity: iPad, deviceName: "iPad", trustsHostKey: { $0 == macKey })
        // The impostor claims the Mac's public key but holds a different private key.
        var host = HostHandshake(identity: impostor, hostName: "Studio Mac", trustsClientKey: { _ in true })
        var hello = try HandshakeMessage.decode(try host.receive(clientHelloData: try client.hello()))
        guard case var .hostHello(body) = hello else { Issue.record("expected hostHello"); return }
        body.identityKey = macKey
        hello = .hostHello(body)
        let (reveal, clientSide) = try client.receive(hostHelloData: try hello.encoded())
        let hostSide = try host.receive(revealData: reveal)
        #expect(!clientSide.needsPairing)
        #expect(throws: MirageError.handshakeFailed) { try deliver(.goodbye, from: clientSide, to: hostSide) }
    }

    @Test func aRejectionReachesTheClient() throws {
        var client = ClientHandshake(identity: iPad, deviceName: "iPad", trustsHostKey: { _ in false })
        _ = try client.hello()
        let rejection = try HandshakeMessage.rejected(reason: "Too many attempts").encoded()
        #expect(throws: MirageError.rejected("Too many attempts")) { try client.receive(hostHelloData: rejection) }
    }
}

struct SecureChannelTests {
    private let a = SymmetricKey(size: .bits256), b = SymmetricKey(size: .bits256)

    @Test func rejectsTamperingAndReplay() throws {
        var sender = SecureChannel(sendKey: a, receiveKey: b)
        var receiver = SecureChannel(sendKey: b, receiveKey: a)
        let first = try sender.seal(Frame(kind: .control, payload: Data("one".utf8)))
        let second = try sender.seal(Frame(kind: .control, payload: Data("two".utf8)))

        var tampered = first
        tampered.payload[0] ^= 1
        let copy = receiver
        #expect(throws: MirageError.handshakeFailed) { try open(tampered, with: copy) }

        var relabeled = first
        relabeled.kind = .video
        #expect(throws: MirageError.handshakeFailed) { try open(relabeled, with: copy) }

        // Out of order fails; in order works; a replay fails.
        #expect(throws: MirageError.handshakeFailed) { try open(second, with: copy) }
        let opened = try receiver.open(first)
        #expect(opened.payload == Data("one".utf8))
        #expect(throws: MirageError.handshakeFailed) { try open(first, with: receiver) }
    }
}

struct PairingThrottleTests {
    @Test func allowsAFewAttemptsPerWindow() {
        var throttle = PairingThrottle(maxAttempts: 2, window: 60)
        let start = Date()
        let results = [0, 1, 2, 62].map { throttle.allowsAttempt(at: start.addingTimeInterval($0)) }
        #expect(results == [true, true, false, true])
    }
}

private func deliver(_ message: WireMessage, from sender: HandshakeResult, to receiver: HandshakeResult) throws {
    var out = sender.channel
    var into = receiver.channel
    _ = try into.open(out.seal(try .control(message)))
}

private func open(_ frame: Frame, with channel: SecureChannel) throws {
    var channel = channel
    _ = try channel.open(frame)
}
