// Components/CodeCells.swift
// Mirage

import SwiftUI

/// A pairing code as six glass cells in two groups of three, the same on the Mac and the device.
struct CodeCells: View {
    let code: String
    var isFocused = false
    var hasError = false
    var cellWidth: CGFloat = 48

    var body: some View {
        GlassGroup(spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                ForEach(0 ..< 6, id: \.self) { index in
                    if index == 3 { Spacer().frame(width: Theme.Spacing.sm) }
                    cell(index)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func cell(_ index: Int) -> some View {
        let digits = Array(code)
        let isCurrent = isFocused && index == min(digits.count, 5)
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return Text(index < digits.count ? String(digits[index]) : "")
            .font(.pairingCode)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.textPrimary)
            .frame(width: cellWidth, height: cellWidth * 1.25)
            .background(Theme.subtleFill, in: shape)
            .glass(in: shape)
            .overlay {
                shape.strokeBorder(hasError ? Theme.danger : Theme.accent, lineWidth: 2)
                    .opacity(hasError || isCurrent ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.15), value: code)
    }
}

#Preview {
    VStack(spacing: 20) {
        CodeCells(code: "123456")
        CodeCells(code: "12", isFocused: true)
        CodeCells(code: "123456", hasError: true, cellWidth: 38)
    }
    .padding()
    .background(GlowBackdrop())
}
