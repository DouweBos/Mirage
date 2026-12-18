// Input/MacKeyCode.swift
// MirageKit
//
// iPadOS reports keys as USB HID usages; macOS posts them as its own virtual key codes (kVK_*).

import Foundation

public nonisolated enum MacKeyCode {
    public static let command: UInt16 = 0x37
    public static let shift: UInt16 = 0x38
    public static let capsLock: UInt16 = 0x39
    public static let option: UInt16 = 0x3A
    public static let control: UInt16 = 0x3B
    public static let rightCommand: UInt16 = 0x36
    public static let rightShift: UInt16 = 0x3C
    public static let rightOption: UInt16 = 0x3D
    public static let rightControl: UInt16 = 0x3E
    public static let function: UInt16 = 0x3F
    public static let tab: UInt16 = 0x30
    public static let space: UInt16 = 0x31
    public static let escape: UInt16 = 0x35

    /// The Mac key for a keyboard-page HID usage, or nil for keys the Mac doesn't have.
    public static func fromHIDUsage(_ usage: Int) -> UInt16? {
        if let letter = letters[usage] { return letter }
        return others[usage]
    }

    /// The key that types a character on a US Mac keyboard, and whether it needs shift; nil for anything else.
    /// Lets a modifier held on screen combine with what the on-screen keyboard types, as in ⌃C.
    public static func forCharacter(_ character: Character) -> (keyCode: UInt16, shift: Bool)? {
        let text = String(character)
        if let code = unshifted[text.lowercased()] { return (code, text != text.lowercased()) }
        if let base = shifted[text], let code = unshifted[base] { return (code, true) }
        return nil
    }

    private static let unshifted: [String: UInt16] = {
        var keys: [String: UInt16] = [
            "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "5": 0x17, "6": 0x16, "7": 0x1A, "8": 0x1C, "9": 0x19, "0": 0x1D,
            "-": 0x1B, "=": 0x18, "[": 0x21, "]": 0x1E, "\\": 0x2A, ";": 0x29, "'": 0x27, "`": 0x32, ",": 0x2B, ".": 0x2F,
            "/": 0x2C, " ": space, "\t": tab, "\n": 0x24,
        ]
        for (offset, letter) in "abcdefghijklmnopqrstuvwxyz".enumerated() { keys[String(letter)] = letters[0x04 + offset] }
        return keys
    }()

    private static let shifted: [String: String] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "~": "`", "<": ",", ">": ".", "?": "/",
    ]

    /// Which modifier a Mac key code is, for keeping the host's modifier state in step.
    public static func modifier(for keyCode: UInt16) -> InputEvent.Modifiers? {
        switch keyCode {
        case command, rightCommand: .command
        case shift, rightShift: .shift
        case option, rightOption: .option
        case control, rightControl: .control
        case function: .function
        case capsLock: .capsLock
        default: nil
        }
    }

    // a...z are HID 0x04...0x1D.
    private static let letters: [Int: UInt16] = {
        let codes: [UInt16] = [0x00, 0x0B, 0x08, 0x02, 0x0E, 0x03, 0x05, 0x04, 0x22, 0x26, 0x28, 0x25, 0x2E,
                               0x2D, 0x1F, 0x23, 0x0C, 0x0F, 0x01, 0x11, 0x20, 0x09, 0x0D, 0x07, 0x10, 0x06]
        return Dictionary(uniqueKeysWithValues: codes.enumerated().map { (0x04 + $0.offset, $0.element) })
    }()

    private static let others: [Int: UInt16] = [
        // 1...9, 0
        0x1E: 0x12, 0x1F: 0x13, 0x20: 0x14, 0x21: 0x15, 0x22: 0x17, 0x23: 0x16, 0x24: 0x1A, 0x25: 0x1C, 0x26: 0x19, 0x27: 0x1D,
        0x28: 0x24, // return
        0x29: escape,
        0x2A: 0x33, // delete (backspace)
        0x2B: tab,
        0x2C: space,
        0x2D: 0x1B, 0x2E: 0x18, 0x2F: 0x21, 0x30: 0x1E, 0x31: 0x2A, 0x32: 0x2A, // - = [ ] \ (non-US #)
        0x33: 0x29, 0x34: 0x27, 0x35: 0x32, 0x36: 0x2B, 0x37: 0x2F, 0x38: 0x2C, // ; ' ` , . /
        0x39: capsLock,
        // F1...F12
        0x3A: 0x7A, 0x3B: 0x78, 0x3C: 0x63, 0x3D: 0x76, 0x3E: 0x60, 0x3F: 0x61,
        0x40: 0x62, 0x41: 0x64, 0x42: 0x65, 0x43: 0x6D, 0x44: 0x67, 0x45: 0x6F,
        0x49: 0x72, // insert → help
        0x4A: 0x73, 0x4B: 0x74, 0x4C: 0x75, 0x4D: 0x77, 0x4E: 0x79, // home, page up, forward delete, end, page down
        0x4F: 0x7C, 0x50: 0x7B, 0x51: 0x7D, 0x52: 0x7E, // right, left, down, up
        0x53: 0x47, // num lock → keypad clear
        0x54: 0x4B, 0x55: 0x43, 0x56: 0x4E, 0x57: 0x45, 0x58: 0x4C, // keypad / * - + enter
        0x59: 0x53, 0x5A: 0x54, 0x5B: 0x55, 0x5C: 0x56, 0x5D: 0x57, 0x5E: 0x58, 0x5F: 0x59, 0x60: 0x5B, 0x61: 0x5C, // keypad 1...9
        0x62: 0x52, 0x63: 0x41, // keypad 0 .
        0x64: 0x0A, // non-US \ → ISO §
        0x67: 0x51, // keypad =
        // F13...F20
        0x68: 0x69, 0x69: 0x6B, 0x6A: 0x71, 0x6B: 0x6A, 0x6C: 0x40, 0x6D: 0x4F, 0x6E: 0x50, 0x6F: 0x5A,
        0x7F: 0x4A, 0x80: 0x48, 0x81: 0x49, // mute, volume up, volume down
        0xE0: control, 0xE1: shift, 0xE2: option, 0xE3: command,
        0xE4: rightControl, 0xE5: rightShift, 0xE6: rightOption, 0xE7: rightCommand,
    ]
}
