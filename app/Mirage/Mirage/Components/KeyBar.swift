// Components/KeyBar.swift
// Mirage
//
// The keys a terminal or editor needs that the on-screen keyboard lacks, above it: Esc, Tab, modifiers and arrows.

import MirageKit
import SwiftUI

enum KeyBarKey: CaseIterable, Identifiable {
    case escape, tab, left, down, up, right

    var id: Self { self }

    var keyCode: UInt16 {
        switch self {
        case .escape: MacKeyCode.escape
        case .tab: MacKeyCode.tab
        case .left: 0x7B
        case .down: 0x7D
        case .up: 0x7E
        case .right: 0x7C
        }
    }

    var symbol: String {
        switch self {
        case .escape: "escape"
        case .tab: "arrow.right.to.line"
        case .left: "arrow.left"
        case .down: "arrow.down"
        case .up: "arrow.up"
        case .right: "arrow.right"
        }
    }

    var label: String {
        switch self {
        case .escape: "Escape"
        case .tab: "Tab"
        case .left: "Left Arrow"
        case .down: "Down Arrow"
        case .up: "Up Arrow"
        case .right: "Right Arrow"
        }
    }
}

/// Which modifiers are latched for the next key; a tap latches one, a second tap lets go.
@MainActor
@Observable
final class KeyBarState {
    var latched: InputEvent.Modifiers = []

    func toggle(_ modifier: InputEvent.Modifiers) {
        if latched.contains(modifier) { latched.remove(modifier) } else { latched.insert(modifier) }
    }

    /// The modifiers for this key press; latched ones apply once.
    func take() -> InputEvent.Modifiers {
        defer { latched = [] }
        return latched
    }
}

struct KeyBar: View {
    let state: KeyBarState
    let press: (KeyBarKey) -> Void

    private struct ModifierKey {
        let modifier: InputEvent.Modifiers
        let symbol: String
        let label: String
    }

    private static let modifiers = [
        ModifierKey(modifier: .control, symbol: "control", label: "Control"),
        ModifierKey(modifier: .option, symbol: "option", label: "Option"),
        ModifierKey(modifier: .command, symbol: "command", label: "Command")
    ]

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            key(.escape)
            key(.tab)
            ForEach(Self.modifiers, id: \.symbol) { key in
                let isOn = state.latched.contains(key.modifier)
                Button { state.toggle(key.modifier) } label: { cap(key.symbol, isOn: isOn) }
                    .accessibilityLabel(key.label)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            Spacer(minLength: Theme.Spacing.xs)
            ForEach([KeyBarKey.left, .down, .up, .right]) { key($0) }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity)
        .background(Theme.surface.opacity(0.92))
    }

    private func key(_ key: KeyBarKey) -> some View {
        Button { press(key) } label: { cap(key.symbol, isOn: false) }
            .accessibilityLabel(key.label)
    }

    private func cap(_ symbol: String, isOn: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(isOn ? Theme.onAccent : Theme.textPrimary)
            .frame(width: 38, height: 34)
            .background(isOn ? Theme.accent : Theme.subtleFill, in: RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            .contentShape(Rectangle())
    }
}

#Preview {
    let state = KeyBarState()
    state.latched = .control
    return KeyBar(state: state) { _ in }
        .frame(width: 393)
}
