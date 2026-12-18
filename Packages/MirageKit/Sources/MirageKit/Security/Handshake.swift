// Security/Handshake.swift
// MirageKit
//
// Key exchange at the start of every connection. Ephemeral keys give forward secrecy; the identity keys
// authenticate paired devices. Unpaired devices go on to `PasskeyProof` inside the sealed session.

import CryptoKit
import Foundation

public nonisolated struct ClientHello: Codable, Hashable, Sendable {
    public var protocolVersion: Int
    public var deviceName: String
    public var identityKey: Data
    /// SHA-256 of the ephemeral key and nonce revealed in `ClientReveal`.
    public var commitment: Data
}

public nonisolated struct HostHello: Codable, Hashable, Sendable {
    public var protocolVersion: Int
    public var hostName: String
    public var identityKey: Data
    public var ephemeralKey: Data
    public var nonce: Data
    /// Whether the host already trusts the client's identity key.
    public var trustsClient: Bool
}

public nonisolated struct ClientReveal: Codable, Hashable, Sendable {
    public var ephemeralKey: Data
    public var nonce: Data
    /// Whether the client already trusts the host's identity key.
    public var trustsHost: Bool
}

public nonisolated enum HandshakeMessage: Codable, Hashable, Sendable {
    case clientHello(ClientHello)
    case hostHello(HostHello)
    case clientReveal(ClientReveal)
    case rejected(reason: String)

    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
    public static func decode(_ data: Data) throws -> HandshakeMessage { try JSONDecoder().decode(Self.self, from: data) }
}

/// What both sides know once the exchange completes.
public nonisolated struct HandshakeResult: Sendable {
    public let channel: SecureChannel
    public let peerIdentityKey: Data
    public let peerName: String
    /// Either side doesn't trust the other yet, so the user has to enter the Mac's code.
    public let needsPairing: Bool
    /// Binds the pairing proof to this session.
    public let sessionID: Data

    public var peerFingerprint: String { DeviceIdentity.fingerprint(of: peerIdentityKey) }
}

public nonisolated struct ClientHandshake: Sendable {
    private let identity: DeviceIdentity
    private let deviceName: String
    private let trustsHostKey: @Sendable (Data) -> Bool
    private let ephemeral = Curve25519.KeyAgreement.PrivateKey()
    private let nonce = ClientHandshake.randomNonce()
    private var helloData = Data()

    public init(identity: DeviceIdentity, deviceName: String, trustsHostKey: @escaping @Sendable (Data) -> Bool) {
        self.identity = identity
        self.deviceName = deviceName
        self.trustsHostKey = trustsHostKey
    }

    public mutating func hello() throws -> Data {
        let commitment = Data(SHA256.hash(data: ephemeral.publicKey.rawRepresentation + nonce))
        let hello = ClientHello(protocolVersion: MirageService.protocolVersion, deviceName: deviceName,
                                identityKey: identity.publicKey, commitment: commitment)
        helloData = try HandshakeMessage.clientHello(hello).encoded()
        return helloData
    }

    /// Takes the host's hello and returns the reveal to send, with the session's keys.
    public func receive(hostHelloData: Data) throws -> (reveal: Data, result: HandshakeResult) {
        let message = try HandshakeMessage.decode(hostHelloData)
        if case let .rejected(reason) = message { throw MirageError.rejected(reason) }
        guard case let .hostHello(host) = message else { throw MirageError.unexpectedFrame }
        guard host.protocolVersion == MirageService.protocolVersion else {
            throw MirageError.incompatibleVersion(host: host.protocolVersion, client: MirageService.protocolVersion)
        }
        let trustsHost = trustsHostKey(host.identityKey)
        let reveal = ClientReveal(ephemeralKey: ephemeral.publicKey.rawRepresentation, nonce: nonce, trustsHost: trustsHost)
        let revealData = try HandshakeMessage.clientReveal(reveal).encoded()
        let keys = try SessionKeys.derive(
            ephemeral: ephemeral, peerEphemeral: host.ephemeralKey, identity: identity.privateKey, peerIdentity: host.identityKey,
            transcript: helloData + hostHelloData + revealData
        )
        let result = HandshakeResult(
            channel: SecureChannel(sendKey: keys.clientToHost, receiveKey: keys.hostToClient),
            peerIdentityKey: host.identityKey, peerName: host.hostName, needsPairing: !(trustsHost && host.trustsClient),
            sessionID: keys.sessionID
        )
        return (revealData, result)
    }

    static func randomNonce() -> Data {
        Data(SymmetricKey(size: .bits256).withUnsafeBytes { Array($0) })
    }
}

public nonisolated struct HostHandshake: Sendable {
    private let identity: DeviceIdentity
    private let hostName: String
    private let trustsClientKey: @Sendable (Data) -> Bool
    private let ephemeral = Curve25519.KeyAgreement.PrivateKey()
    private let nonce = ClientHandshake.randomNonce()
    private var client: ClientHello?
    private var transcript = Data()
    private var trustsClient = false

    public init(identity: DeviceIdentity, hostName: String, trustsClientKey: @escaping @Sendable (Data) -> Bool) {
        self.identity = identity
        self.hostName = hostName
        self.trustsClientKey = trustsClientKey
    }

    public var clientName: String? { client?.deviceName }
    public var clientIdentityKey: Data? { client?.identityKey }

    public mutating func receive(clientHelloData: Data) throws -> Data {
        guard case let .clientHello(hello) = try HandshakeMessage.decode(clientHelloData) else { throw MirageError.unexpectedFrame }
        guard hello.protocolVersion == MirageService.protocolVersion else {
            throw MirageError.incompatibleVersion(host: MirageService.protocolVersion, client: hello.protocolVersion)
        }
        client = hello
        trustsClient = trustsClientKey(hello.identityKey)
        let reply = HostHello(protocolVersion: MirageService.protocolVersion, hostName: hostName, identityKey: identity.publicKey,
                              ephemeralKey: ephemeral.publicKey.rawRepresentation, nonce: nonce, trustsClient: trustsClient)
        let replyData = try HandshakeMessage.hostHello(reply).encoded()
        transcript = clientHelloData + replyData
        return replyData
    }

    public func receive(revealData: Data) throws -> HandshakeResult {
        guard let client else { throw MirageError.unexpectedFrame }
        guard case let .clientReveal(reveal) = try HandshakeMessage.decode(revealData) else { throw MirageError.unexpectedFrame }
        guard Data(SHA256.hash(data: reveal.ephemeralKey + reveal.nonce)) == client.commitment else {
            throw MirageError.handshakeFailed
        }
        let keys = try SessionKeys.derive(
            ephemeral: ephemeral, peerEphemeral: reveal.ephemeralKey, identity: identity.privateKey, peerIdentity: client.identityKey,
            transcript: transcript + revealData
        )
        return HandshakeResult(
            channel: SecureChannel(sendKey: keys.hostToClient, receiveKey: keys.clientToHost),
            peerIdentityKey: client.identityKey, peerName: client.deviceName, needsPairing: !(trustsClient && reveal.trustsHost),
            sessionID: keys.sessionID
        )
    }
}

nonisolated struct SessionKeys {
    let clientToHost: SymmetricKey
    let hostToClient: SymmetricKey
    let sessionID: Data

    static func derive(ephemeral: Curve25519.KeyAgreement.PrivateKey, peerEphemeral: Data,
                       identity: Curve25519.KeyAgreement.PrivateKey, peerIdentity: Data, transcript: Data) throws -> SessionKeys {
        let ephemeralSecret = try ephemeral.sharedSecretFromKeyAgreement(
            with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerEphemeral))
        let staticSecret = try identity.sharedSecretFromKeyAgreement(
            with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerIdentity))
        let material = ephemeralSecret.withUnsafeBytes { Data($0) } + staticSecret.withUnsafeBytes { Data($0) }
        // A low-order peer key yields an all-zero secret; refuse it rather than derive predictable keys.
        guard ephemeralSecret.withUnsafeBytes({ $0.contains { $0 != 0 } }),
              staticSecret.withUnsafeBytes({ $0.contains { $0 != 0 } }) else { throw MirageError.handshakeFailed }
        let ikm = SymmetricKey(data: material)
        let salt = Data(SHA256.hash(data: transcript))
        func derive(_ info: String, _ count: Int) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: ikm, salt: salt, info: Data(info.utf8), outputByteCount: count)
        }
        return SessionKeys(
            clientToHost: derive("mirage client to host", 32), hostToClient: derive("mirage host to client", 32),
            sessionID: derive("mirage session", 16).withUnsafeBytes { Data($0) }
        )
    }
}
