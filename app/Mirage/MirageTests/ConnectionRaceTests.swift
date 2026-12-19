// ConnectionRaceTests.swift
// MirageTests

import Foundation
import MirageKit
import Network
import Testing
@testable import Mirage

@Suite(.timeLimit(.minutes(1)))
struct ConnectionRaceTests {
    /// A listener on loopback that greets each connection with a plain handshake frame (sealed ones wait for keys).
    private func listener(greeting: String) async throws -> (NWListener, NWEndpoint.Port) {
        let parameters = FramedConnection.parameters()
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { connection in
            let framed = FramedConnection(connection: connection, label: "test.host")
            framed.start { event in if case .ready = event { framed.send(Frame.handshake(Data(greeting.utf8))) } }
            Self.retained.append(framed)
        }
        let port: NWEndpoint.Port = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: listener.stateUpdateHandler = nil; continuation.resume(returning: listener.port!)
                case let .failed(error): listener.stateUpdateHandler = nil; continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: .global())
        }
        return (listener, port)
    }

    nonisolated(unsafe) private static var retained: [FramedConnection] = []

    private func loopback(_ port: NWEndpoint.Port) -> NWEndpoint {
        .hostPort(host: "127.0.0.1", port: port)
    }

    /// A port nothing listens on: refused straight away, like a stale address.
    private func deadEndpoint() async throws -> NWEndpoint {
        let (listener, port) = try await listener(greeting: "")
        listener.cancel()
        try await Task.sleep(for: .milliseconds(50))
        return loopback(port)
    }

    private func firstMessage(racing endpoints: [NWEndpoint]) async throws -> String {
        let race = ConnectionRace()
        let received = AsyncStream<String>.makeStream()
        let winner = try await race.first(of: endpoints, label: "test.client") { _, event in
            if case let .frame(frame) = event { received.continuation.yield(String(bytes: frame.payload, encoding: .utf8) ?? "") }
        }
        defer { winner.cancel() }
        for await message in received.stream { return message }
        throw CancellationError()
    }

    @Test func aStaleAddressLosesToTheWorkingOne() async throws {
        let (listener, port) = try await listener(greeting: "hello")
        defer { listener.cancel() }
        let message = try await firstMessage(racing: [try await deadEndpoint(), loopback(port)])
        #expect(message == "hello")
    }

    @Test func theFirstReadyWinsAndTheOtherIsDropped() async throws {
        let (first, firstPort) = try await listener(greeting: "first")
        let (second, secondPort) = try await listener(greeting: "second")
        defer { first.cancel(); second.cancel() }
        let message = try await firstMessage(racing: [loopback(firstPort), loopback(secondPort)])
        #expect(["first", "second"].contains(message))
    }

    @Test func failsWhenNothingAnswers() async throws {
        let race = ConnectionRace()
        await #expect(throws: (any Error).self) {
            _ = try await race.first(of: [try await deadEndpoint(), try await deadEndpoint()], label: "test.client") { _, _ in }
        }
    }

    @Test func cancellingStopsAPendingRace() async throws {
        let race = ConnectionRace()
        // A Bonjour name nobody advertises: cancelled before it can resolve or give up.
        let task = Task {
            try await race.first(of: [.service(name: "Nobody", type: "_mirage-test._tcp", domain: "local.", interface: nil)],
                                 label: "test.client") { _, _ in }
        }
        race.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
}
