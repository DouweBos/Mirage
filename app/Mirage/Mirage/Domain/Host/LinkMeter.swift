// Domain/Host/LinkMeter.swift
// Mirage
//
// Round trips and delivered throughput from pings on the stream's own connection: TCP keeps order, so a pong means
// everything sent before its ping has arrived. On a saturated link that delivery rate is the link's capacity.

#if os(macOS)
import Foundation

final class LinkMeter {
    struct Sample {
        let roundTripMilliseconds: Double
        /// Over the last few pongs; nil until there are two.
        let deliveredBitsPerSecond: Double?
    }

    private var sentBefore: [Double: Int] = [:]
    private var deliveries: [(at: Double, bytes: Int)] = []

    func pinged(at sentAt: Double, sentBytes: Int) {
        sentBefore[sentAt] = sentBytes
        // Pongs that never come (a closed connection) shouldn't pile up.
        if sentBefore.count > 32, let oldest = sentBefore.keys.min() { sentBefore[oldest] = nil }
    }

    func ponged(sentAt: Double, now: Double = Date().timeIntervalSinceReferenceDate) -> Sample {
        let roundTrip = (now - sentAt) * 1000
        guard let bytes = sentBefore.removeValue(forKey: sentAt) else { return Sample(roundTripMilliseconds: roundTrip, deliveredBitsPerSecond: nil) }
        deliveries.append((now, bytes))
        if deliveries.count > 3 { deliveries.removeFirst() }
        guard let first = deliveries.first, deliveries.count > 1, now - first.at > 0.05 else {
            return Sample(roundTripMilliseconds: roundTrip, deliveredBitsPerSecond: nil)
        }
        return Sample(roundTripMilliseconds: roundTrip, deliveredBitsPerSecond: Double(bytes - first.bytes) * 8 / (now - first.at))
    }
}
#endif
