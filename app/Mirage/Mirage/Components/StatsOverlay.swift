// Components/StatsOverlay.swift
// Mirage
//
// A small glass readout of how the stream is doing, for telling a slow network from a slow Mac.

import SwiftUI

struct StatsOverlay: View {
    let stats: StreamStats
    /// Phones leave out the resolution and pack closer, to keep clear of the Mac's Dock.
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? Theme.Spacing.sm : Theme.Spacing.md) {
            item("timer", stats.roundTrip.map { String(format: "%.0f ms", $0) } ?? "– ms", tint: roundTripTint)
            item("film.stack", String(format: "%.0f fps", stats.framesPerSecond))
            item("speedometer", String(format: "%.1f Mb/s", stats.megabitsPerSecond))
            item("exclamationmark.triangle", "\(stats.dropped) lost", tint: stats.dropped > 0 ? Theme.warning : Theme.textSecondary)
            if stats.width > 0, !isCompact {
                item("rectangle", "\(stats.width)×\(stats.height)")
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 6)
        .glass()
        .accessibilityElement(children: .combine)
    }

    /// Past about 30 ms a pointer starts to feel behind the finger.
    private var roundTripTint: Color {
        guard let roundTrip = stats.roundTrip else { return Theme.textSecondary }
        if roundTrip < 30 { return Theme.success }
        return roundTrip < 80 ? Theme.warning : Theme.danger
    }

    private func item(_ symbol: String, _ value: String, tint: Color = Theme.textSecondary) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: symbol).font(.caption2.weight(.semibold)).foregroundStyle(tint)
            Text(value).font(.monoCaption).foregroundStyle(Theme.textPrimary)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.md) {
        StatsOverlay(stats: StreamStats(roundTrip: 6, framesPerSecond: 60, megabitsPerSecond: 24.6, dropped: 0, width: 2560, height: 1440))
        StatsOverlay(stats: StreamStats(roundTrip: 95, framesPerSecond: 21, megabitsPerSecond: 4.2, dropped: 12, width: 1920, height: 1080))
        StatsOverlay(stats: StreamStats(roundTrip: 4, framesPerSecond: 60, megabitsPerSecond: 18, width: 1920, height: 1080), isCompact: true)
        StatsOverlay(stats: StreamStats())
    }
    .padding()
    .background(Theme.background)
}
