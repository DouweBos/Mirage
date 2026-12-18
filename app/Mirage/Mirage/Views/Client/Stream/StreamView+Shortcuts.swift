// Views/Client/Stream/StreamView+Shortcuts.swift
// Mirage
//
// Shortcuts iPadOS would take for itself, claimed first and sent to the Mac.

#if os(iOS)
import MirageKit
import UIKit

extension StreamView {
    struct PassThrough {
        let input: String
        let flags: UIKeyModifierFlags
        let keyCode: UInt16

        init(_ input: String, _ flags: UIKeyModifierFlags, _ keyCode: UInt16) {
            self.input = input
            self.flags = flags
            self.keyCode = keyCode
        }
    }

    private static let passThrough = [
        PassThrough("\t", .command, MacKeyCode.tab), PassThrough("\t", [.command, .shift], MacKeyCode.tab),
        PassThrough(" ", .command, MacKeyCode.space), PassThrough("`", .command, 0x32),
        PassThrough("h", .command, 0x04), PassThrough("q", .command, 0x0C), PassThrough("w", .command, 0x0D),
        PassThrough("m", .command, 0x2E),
        // Code completion in Xcode and VS Code; iPadOS would switch keyboard languages.
        PassThrough(" ", .control, MacKeyCode.space),
        PassThrough("3", [.command, .shift], 0x14), PassThrough("4", [.command, .shift], 0x15),
        PassThrough("5", [.command, .shift], 0x17), PassThrough("d", [.command, .alternate], 0x02),
        PassThrough(UIKeyCommand.inputLeftArrow, .control, 0x7B), PassThrough(UIKeyCommand.inputRightArrow, .control, 0x7C),
        PassThrough(UIKeyCommand.inputDownArrow, .control, 0x7D), PassThrough(UIKeyCommand.inputUpArrow, .control, 0x7E)
    ]

    override var keyCommands: [UIKeyCommand]? {
        guard isInteractive else { return nil }
        return Self.passThrough.map { shortcut in
            let command = UIKeyCommand(input: shortcut.input, modifierFlags: shortcut.flags, action: #selector(passThroughCommand(_:)))
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
    }

    static func passThroughCommand(for key: UIKey) -> UInt16? {
        let flags = key.modifierFlags.intersection([.command, .control, .alternate, .shift])
        let input = key.charactersIgnoringModifiers.lowercased()
        return passThrough.first { $0.flags == flags && $0.input == input }?.keyCode
    }

    /// Modifiers are already down on the Mac from their own presses; this sends the key itself.
    @objc private func passThroughCommand(_ command: UIKeyCommand) {
        guard let match = Self.passThrough.first(where: { $0.input == command.input && $0.flags == command.modifierFlags }) else { return }
        let modifiers = Self.modifiers(command.modifierFlags)
        send(.key(keyCode: match.keyCode, isDown: true, modifiers: modifiers))
        send(.key(keyCode: match.keyCode, isDown: false, modifiers: modifiers))
    }
}
#endif
