// LatencyBenchmarks.swift
// MirageTests
//
// Input-to-picture latency on this Mac, per scenario and link. Off unless MIRAGE_BENCH is set: run it with scripts/latency.sh.

#if os(macOS)
import Foundation
import MirageKit
import Testing

private let benchEnvironment = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: benchEnvironment["MIRAGE_BENCH"] == "1"))
@MainActor
struct LatencyBenchmarks {
    @Test func inputToPicture() async throws {
        let env = benchEnvironment
        let scenarios = try list(env["MIRAGE_BENCH_SCENARIOS"]).map { name in
            try #require(LatencyScenario.named(name), "Unknown scenario \(name)")
        }
        let links = try list(env["MIRAGE_BENCH_LINKS"]).map { name in try #require(LinkProfile.named(name), "Unknown link \(name)") }
        let seconds = env["MIRAGE_BENCH_SECONDS"].flatMap(Double.init) ?? 10
        let codec: VideoPacket.Codec? = switch env["MIRAGE_BENCH_CODEC"] {
        case "hevc": .hevc
        case "h264": .h264
        default: nil
        }
        var results: [LatencyResult] = []
        var failures: [String] = []
        for link in links.isEmpty ? LinkProfile.all : links {
            for scenario in scenarios.isEmpty ? LatencyScenario.all : scenarios {
                do {
                    let result = try await LatencyHarness(scenario: scenario, link: link, codec: codec).run(seconds: seconds)
                    #expect(result.measured > 0, "\(result.key) measured nothing")
                    results.append(result)
                } catch {
                    failures.append("\(scenario.name)/\(link.name): \(error)")
                    Issue.record(error, "\(scenario.name)/\(link.name)")
                }
            }
        }
        let baseline = env["MIRAGE_BENCH_BASELINE"].flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
            .flatMap { try? JSONDecoder().decode([LatencyResult].self, from: $0) } ?? []
        let report = LatencyReport(results: results, baseline: baseline, failures: failures)
        if let output = env["MIRAGE_BENCH_OUTPUT"] {
            let directory = URL(fileURLWithPath: output)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(results).write(to: directory.appendingPathComponent("latest.json"))
            try report.table.write(to: directory.appendingPathComponent("latest.txt"), atomically: true, encoding: .utf8)
        }
        print(report.table)
        if env["MIRAGE_BENCH_STRICT"] == "1" {
            for regression in report.regressions { Issue.record("\(regression)") }
        }
    }

    private func list(_ value: String?) -> [String] {
        (value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// The numbers as a table, next to the saved baseline when there is one.
nonisolated struct LatencyReport {
    let results: [LatencyResult]
    let baseline: [LatencyResult]
    var failures: [String] = []

    /// A p50 more than 10% and 1.5 ms worse than the baseline's. The p95 moves a few ms between runs, too much to gate on.
    var regressions: [String] {
        results.compactMap { result in
            guard let before = baseline.first(where: { $0.key == result.key }) else { return nil }
            let limit = max(before.total.p50 * 1.1, before.total.p50 + 1.5)
            guard result.total.p50 > limit else { return nil }
            return "\(result.key): p50 \(format(result.total.p50)) ms, was \(format(before.total.p50)) ms"
        }
    }

    var table: String {
        let stream = results.first.map { "\($0.codec) \($0.streamSize)" } ?? ""
        var lines = ["Input to decoded picture, in ms (display adds up to one refresh). \(stream)",
                     "",
                     pad(["scenario", "link", "p50", "p95", "p99", "max", "after pause p95", "uplink", "capture", "encode", "send", "decode",
                          "Mb/s", "frames", "vs baseline p50/p95"])]
        for result in results {
            let before = baseline.first { $0.key == result.key }
            let delta = before.map { "\(signed(result.total.p50 - $0.total.p50)) / \(signed(result.total.p95 - $0.total.p95))" } ?? "–"
            lines.append(pad([
                result.scenario, result.link, format(result.total.p50), format(result.total.p95), format(result.total.p99),
                format(result.total.max), !result.firstAfterPause.isEmpty ? format(result.firstAfterPause.p95) : "–",
                format(result.uplink.p50), format(result.captureWait.p50), format(result.encode.p50), format(result.send.p50),
                format(result.decode.p50),
                String(format: "%.1f", result.megabitsPerSecond), "\(result.framesDecoded)/\(result.framesCaptured)", delta
            ]))
        }
        if !failures.isEmpty { lines += ["", "Failed:"] + failures.map { "  \($0)" } }
        if !regressions.isEmpty { lines += ["", "Regressions:"] + regressions.map { "  \($0)" } }
        return lines.joined(separator: "\n") + "\n"
    }

    private func pad(_ columns: [String]) -> String {
        let widths = [9, 10, 7, 7, 7, 7, 16, 7, 8, 7, 7, 7, 7, 10, 20]
        return zip(columns, widths).map { $0.padding(toLength: max($1, $0.count), withPad: " ", startingAt: 0) }.joined(separator: " ")
    }

    private func format(_ value: Double) -> String { String(format: "%.1f", value) }
    private func signed(_ value: Double) -> String { String(format: "%+.1f", value) }
}
#endif
