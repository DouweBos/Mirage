// Components/DisplayRow.swift
// Mirage

import MirageKit
import SwiftUI

/// One display: name, resolution and refresh rate, with its badges.
struct DisplayRow: View {
    let display: DisplayInfo
    var isSelected = false

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: display.isVirtual ? "rectangle.dashed" : "display")
                .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(display.name).font(.rowTitle).foregroundStyle(Theme.textPrimary)
                Text("\(display.resolutionDescription) · \(display.refreshRate) Hz")
                    .font(.monoCaption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
            if display.isMain {
                Text("Main")
                    .font(.sectionLabel)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, Theme.Spacing.sm)
                    .padding(.vertical, 2)
                    .background(Theme.subtleFill, in: Capsule())
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

#Preview {
    VStack {
        DisplayRow(display: MockData.displays[0], isSelected: true)
        DisplayRow(display: MockData.displays[1])
    }
    .card()
    .padding()
    .background(Theme.background)
}
