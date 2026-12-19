// Views/Client/Stream/StreamSurface.swift
// Mirage
//
// A display's live stream, with its outline and name until the first frame arrives.

import MirageKit
import SwiftUI

struct StreamSurface: View {
    let display: DisplayInfo
    let role: StreamKey.Role
    var isInteractive = false
    var showsKeyboard = false
    /// Takes hardware keys; in a split only one pane does.
    var isFocused = true
    /// Takes all the space it's offered and places the picture itself, so it can zoom past the picture's edges.
    var fillsSpace = false
    @Environment(ClientViewModel.self) private var client
    /// The video's own size once a frame arrives; it can differ a little from what the display reports.
    @State private var pictureSize: CGSize?
    private var hasPicture: Bool { pictureSize != nil }

    var body: some View {
        ZStack {
            if !hasPicture { DisplayPlaceholder(display: display, isWaiting: channel != nil) }
            #if os(iOS)
            if let channel {
                StreamViewRepresentable(channel: channel, display: display, isInteractive: isInteractive,
                                        showsKeyboard: showsKeyboard && isFocused, isFocused: isFocused,
                                        usesTouchMode: client.usesTouchMode, zoomsToFill: fillsSpace && client.zoomsToFill,
                                        pictureSize: $pictureSize)
                    .opacity(hasPicture ? 1 : 0)
            }
            #endif
        }
        // The stream view has no size of its own; in a scroll view it would collapse without this.
        .modifier(PictureShape(aspectRatio: fillsSpace ? nil : aspectRatio))
        .onChange(of: channel) { pictureSize = nil }
        .task(id: channel) { await askForPicture() }
    }

    /// A still Mac sends nothing new; if the first frame went missing, ask again rather than wait for the screen to change.
    private func askForPicture() async {
        guard let channel else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled, !hasPicture else { return }
            client.requestKeyframe(on: channel)
        }
    }

    private var aspectRatio: CGFloat {
        if let pictureSize, pictureSize.height > 0 { return pictureSize.width / pictureSize.height }
        return display.aspectRatio > 0 ? display.aspectRatio : 16 / 10
    }

    private var channel: UInt8? {
        client.channel(for: display.id, role: role)
    }
}

/// Sizes a stream to its picture, or leaves it the whole space when it places the picture itself.
/// `.aspectRatio(nil, …)` wouldn't do: it takes the content's own ratio instead.
private struct PictureShape: ViewModifier {
    let aspectRatio: CGFloat?

    func body(content: Content) -> some View {
        if let aspectRatio {
            content.aspectRatio(aspectRatio, contentMode: .fit)
        } else {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Where a display's stream draws, at the right aspect ratio, while there's no picture yet.
struct DisplayPlaceholder: View {
    let display: DisplayInfo
    var isWaiting = false

    var body: some View {
        Color.clear
            .glass(in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay {
                VStack(spacing: Theme.Spacing.sm) {
                    if isWaiting { ProgressView().controlSize(.large).padding(.bottom, Theme.Spacing.xs) }
                    Image(systemName: display.symbolName).font(.system(size: 28)).foregroundStyle(Theme.textSecondary)
                    Text(display.name).font(.cardTitle).foregroundStyle(Theme.textPrimary)
                    Text("\(display.resolutionDescription) · \(display.refreshRate) Hz")
                        .font(.monoCaption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .aspectRatio(display.aspectRatio, contentMode: .fit)
    }
}

#if os(iOS)
private struct StreamViewRepresentable: UIViewRepresentable {
    let channel: UInt8
    let display: DisplayInfo
    let isInteractive: Bool
    let showsKeyboard: Bool
    let isFocused: Bool
    let usesTouchMode: Bool
    let zoomsToFill: Bool
    @Binding var pictureSize: CGSize?
    @Environment(ClientViewModel.self) private var client

    final class Coordinator {
        var channel: UInt8?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> StreamView {
        let view = StreamView()
        view.send = { [weak client] in client?.sendInput($0) }
        view.onActivate = { [weak client, weak view] in
            guard let id = view?.displayID else { return }
            client?.focusDisplay(id)
        }
        view.onPaste = { [weak client] in client?.pasteFromDevice() }
        view.onDropFiles = { [weak client] in client?.sendFiles($0) }
        view.onZoomChange = { [weak client, weak view] scale in
            guard let id = view?.displayID else { return }
            client?.rememberZoom(scale.map(Double.init), on: id)
        }
        view.crossEdge = { [weak client, weak view] edge, position in
            guard let id = view?.displayID, let client else { return false }
            return client.crossEdge(from: id, edge: edge, at: position)
        }
        view.switchDisplay = { [weak client] offset in
            if offset > 0 { client?.selectNextDisplay() } else { client?.selectPreviousDisplay() }
        }
        return view
    }

    func updateUIView(_ view: StreamView, context: Context) {
        let showsNewDisplay = view.displayID != display.id
        view.displayID = display.id
        view.isInteractive = isInteractive
        view.usesTouchMode = usesTouchMode
        view.zoomsToFill = zoomsToFill
        if showsNewDisplay, isInteractive {
            view.restoreZoom(client.displayZooms[display.id].map { CGFloat($0) })
        }
        if let pointer = client.macPointer, pointer.display == display.id {
            view.macPointerMoved(to: CGPoint(x: pointer.x, y: pointer.y))
        }
        if display.aspectRatio > 0 { view.contentAspect = display.aspectRatio }
        view.setSoftKeyboardVisible(showsKeyboard)
        view.takesFocus = isFocused
        if isFocused, isInteractive, view.window != nil, !view.isFirstResponder { view.becomeFirstResponder() }
        let binding = $pictureSize
        view.renderer.onSizeChange = { [weak view] size in
            guard size.height > 0 else { return }
            view?.contentAspect = size.width / size.height
            binding.wrappedValue = size
        }
        if context.coordinator.channel != channel {
            context.coordinator.channel = channel
            client.attach(view.renderer, to: channel)
        }
    }

    static func dismantleUIView(_ view: StreamView, coordinator: Coordinator) {
        view.releaseKeys()
        view.stopMomentum()
        view.renderer.onSizeChange = nil
    }
}
#endif
