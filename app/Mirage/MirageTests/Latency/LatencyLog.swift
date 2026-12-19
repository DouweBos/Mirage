// LatencyLog.swift
// MirageTests
//
// Timestamps for every input on its way to the screen, and the numbers they add up to.

#if os(macOS)
import Foundation

/// Written from network, capture and decode queues at once.
nonisolated final class LatencyLog: @unchecked Sendable {
    struct Input {
        var sentAt: Double
        var startsBurst: Bool
        var receivedAt: Double?
        var capturedAt: Double?
        var encodedAt: Double?
        var arrivedAt: Double?
        var decodedAt: Double?
    }

    private let lock = NSLock()
    private var inputs: [Int: Input] = [:]
    private var captures: [BenchScreen.Capture] = []
    private var nextArrival = 0
    private var nextEncode = 0
    private var nextDecode = 0
    private var videoBytes = 0
    private var decodedFrames = 0

    func sent(_ id: Int, startsBurst: Bool) {
        lock.withLock { inputs[id] = Input(sentAt: BenchClock.now(), startsBurst: startsBurst) }
    }

    func received(_ id: Int) {
        let now = BenchClock.now()
        lock.withLock { inputs[id]?.receivedAt = now }
    }

    func captured(_ capture: BenchScreen.Capture) {
        lock.withLock { captures.append(capture) }
    }

    func encoded(timestamp: UInt64) {
        let now = BenchClock.now()
        lock.withLock {
            guard let capture = capture(for: timestamp) else { return }
            while nextEncode <= capture.latestInput {
                inputs[nextEncode]?.encodedAt = now
                nextEncode += 1
            }
        }
    }

    func arrived(timestamp: UInt64, bytes: Int) {
        let now = BenchClock.now()
        lock.withLock {
            videoBytes += bytes
            guard let capture = capture(for: timestamp) else { return }
            while nextArrival <= capture.latestInput {
                inputs[nextArrival]?.arrivedAt = now
                inputs[nextArrival]?.capturedAt = capture.capturedAt
                nextArrival += 1
            }
        }
    }

    func decoded(timestamp: UInt64) {
        let now = BenchClock.now()
        lock.withLock {
            decodedFrames += 1
            guard let capture = capture(for: timestamp) else { return }
            while nextDecode <= capture.latestInput {
                inputs[nextDecode]?.decodedAt = now
                nextDecode += 1
            }
        }
    }

    var hasDecodedFrame: Bool { lock.withLock { decodedFrames > 0 } }

    /// The frame a packet came from. Catch-up and sharpened frames reuse a captured picture a millisecond later.
    private func capture(for timestamp: UInt64) -> BenchScreen.Capture? {
        var low = 0, high = captures.count
        while low < high {
            let middle = (low + high) / 2
            if captures[middle].timestamp <= timestamp { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? captures[low - 1] : nil
    }

    func result(scenario: String, link: LinkProfile, seconds: Double, codec: String, size: String) -> LatencyResult {
        lock.withLock {
            let done = inputs.values.filter { $0.decodedAt != nil && $0.receivedAt != nil && $0.capturedAt != nil && $0.encodedAt != nil }
            func stage(_ value: (Input) -> Double) -> Percentiles {
                Percentiles(done.map { value($0) * 1000 })
            }
            return LatencyResult(
                scenario: scenario, link: link.name, codec: codec, streamSize: size, inputs: inputs.count, measured: done.count,
                total: stage { $0.decodedAt! - $0.sentAt },
                firstAfterPause: Percentiles(done.filter(\.startsBurst).map { ($0.decodedAt! - $0.sentAt) * 1000 }),
                uplink: stage { $0.receivedAt! - $0.sentAt },
                captureWait: stage { max(0, $0.capturedAt! - $0.receivedAt!) },
                encode: stage { $0.encodedAt! - $0.capturedAt! },
                send: stage { max(0, $0.arrivedAt! - $0.encodedAt!) },
                decode: stage { $0.decodedAt! - $0.arrivedAt! },
                megabitsPerSecond: Double(videoBytes * 8) / seconds / 1_000_000,
                framesCaptured: captures.count, framesDecoded: decodedFrames)
        }
    }
}

nonisolated struct Percentiles: Codable, Equatable, Sendable {
    var p50 = 0.0
    var p95 = 0.0
    var p99 = 0.0
    var max = 0.0
    var count = 0
    var isEmpty = true

    private enum CodingKeys: String, CodingKey { case p50, p95, p99, max, count }

    init(_ values: [Double]) {
        let sorted = values.sorted()
        count = sorted.count
        isEmpty = sorted.isEmpty
        guard !sorted.isEmpty else { return }
        func at(_ fraction: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * fraction))] }
        p50 = at(0.5)
        p95 = at(0.95)
        p99 = at(0.99)
        self.max = sorted.last!
    }
}

nonisolated struct LatencyResult: Codable, Equatable, Sendable {
    var scenario: String
    var link: String
    var codec: String
    var streamSize: String
    var inputs: Int
    var measured: Int
    /// Input sent on the client to the frame showing it decoded on the client. Display adds up to one refresh on top.
    var total: Percentiles
    /// Just the first input after a still second: what reaching for the mouse feels like.
    var firstAfterPause: Percentiles
    var uplink: Percentiles
    /// Waiting for the next refresh, as screen capture does.
    var captureWait: Percentiles
    /// Into the encoder until the frame comes out, including any time skipped while the send queue was full.
    var encode: Percentiles
    /// Sealing, the send queue and the link.
    var send: Percentiles
    var decode: Percentiles
    var megabitsPerSecond: Double
    var framesCaptured: Int
    var framesDecoded: Int

    var key: String { "\(scenario)/\(link)" }
}
#endif
