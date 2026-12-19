// Domain/Network/ConnectionRace.swift
// Mirage
//
// Connects to several endpoints for the same Mac at once and keeps the first that's ready: the remembered address
// skips the wait for Bonjour to resolve, and Bonjour still finds a Mac whose address changed.

import Foundation
import Network

nonisolated final class ConnectionRace: @unchecked Sendable {
    private let lock = NSLock()
    private var candidates: [FramedConnection] = []
    private var winner: FramedConnection?
    private var continuation: CheckedContinuation<FramedConnection, Error>?
    private var isFinished = false
    private var lastError: Error?

    /// `events` gets everything the winner says after it's ready, on its queue.
    func first(of endpoints: [NWEndpoint], label: String,
               events: @escaping (FramedConnection, FramedConnection.Event) -> Void) async throws -> FramedConnection {
        try await withCheckedThrowingContinuation { continuation in
            let candidates = endpoints.map { FramedConnection(endpoint: $0, label: label) }
            let wasCancelled = lock.withLock {
                guard !isFinished else { return true }
                self.continuation = continuation
                self.candidates = candidates
                return false
            }
            if wasCancelled { return continuation.resume(throwing: CancellationError()) }
            guard !candidates.isEmpty else { return finish(with: .failure(CancellationError())) }
            for candidate in candidates {
                // Strong on purpose: the winner keeps forwarding after the caller drops the race; a closed connection
                // releases its handler, which breaks the cycle.
                candidate.start { [unowned candidate] event in
                    self.handle(event, from: candidate, events: events)
                }
            }
        }
    }

    /// Stops the race; a pending `first(of:)` throws `CancellationError`.
    func cancel() {
        finish(with: .failure(CancellationError()))
    }

    private func handle(_ event: FramedConnection.Event, from candidate: FramedConnection,
                        events: (FramedConnection, FramedConnection.Event) -> Void) {
        let isWinner = lock.withLock { winner === candidate }
        if isWinner { return events(candidate, event) }
        switch event {
        case .ready:
            finish(with: .success(candidate))
        case let .closed(error):
            let isLast = lock.withLock {
                candidates.removeAll { $0 === candidate }
                if let error { lastError = error }
                return candidates.isEmpty
            }
            if isLast { finish(with: .failure(lock.withLock { lastError } ?? CancellationError())) }
        case .frame:
            break
        }
    }

    private func finish(with result: Result<FramedConnection, Error>) {
        let (continuation, losers): (CheckedContinuation<FramedConnection, Error>?, [FramedConnection]) = lock.withLock {
            guard !isFinished else { return (nil, []) }
            isFinished = true
            if case let .success(candidate) = result { winner = candidate }
            let losers = candidates.filter { $0 !== winner }
            candidates = []
            defer { self.continuation = nil }
            return (self.continuation, losers)
        }
        losers.forEach { $0.cancel() }
        continuation?.resume(with: result)
    }
}
