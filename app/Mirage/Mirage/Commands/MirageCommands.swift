// Commands/MirageCommands.swift
// Mirage
//
// The client's menu items, shown in the keyboard shortcut overlay when a hardware keyboard is attached. They use Control-Option
// so the Mac shortcuts the stream passes through (Cmd-Tab, Cmd-Space, Ctrl-arrows) stay free.

import SwiftUI

struct MirageCommands: Commands {
    let client: ClientViewModel

    var body: some Commands {
        CommandMenu("Display") {
            Button("Next Display") { Task { await client.handle(.nextDisplay) } }
                .keyboardShortcut("]", modifiers: [.control, .option])
                .disabled(!client.isConnected)
            Button("Previous Display") { Task { await client.handle(.previousDisplay) } }
                .keyboardShortcut("[", modifiers: [.control, .option])
                .disabled(!client.isConnected)
            Button(client.showsAllDisplays ? "Show One Display" : "Show All Displays") {
                Task { await client.handle(.toggleAllDisplays) }
            }
            .keyboardShortcut("a", modifiers: [.control, .option])
            .disabled(!client.isConnected)
            Button(client.splitDisplay == nil ? "Show Two Displays" : "Show One Display") {
                Task { await client.handle(.toggleSplit) }
            }
            .keyboardShortcut("s", modifiers: [.control, .option])
            .disabled(!client.isConnected || client.displays.count < 2)
            Button(client.zoomsToFill ? "Zoom to Fit" : "Zoom to Fill") { Task { await client.handle(.toggleZoomToFill) } }
                .keyboardShortcut("f", modifiers: [.control, .option])
                .disabled(!client.isConnected)
            Button("Move Window Here") { Task { await client.handle(.moveWindowHere) } }
                .keyboardShortcut("w", modifiers: [.control, .option])
                .disabled(!client.isConnected)
            Divider()
            Button("Disconnect") { Task { await client.handle(.disconnect) } }
                .keyboardShortcut("d", modifiers: [.control, .option])
                .disabled(!client.isConnected)
        }
    }
}
