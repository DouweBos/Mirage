// Views/Client/ClientViewModel+Streams.swift
// Mirage
//
// Which displays stream on which channels, input, and the session's options.

import Foundation
import MirageKit

/// One stream the client wants: a display in a role. Each gets its own channel and encoder on the Mac.
struct StreamKey: Hashable {
    enum Role: Hashable { case main, thumbnail, external }

    let displayID: UInt32
    let role: Role
}

extension ClientViewModel {
    /// Shows one display. Chosen by hand, the Mac's pointer comes along, so the two stay together.
    func selectDisplay(_ id: UInt32, bringsPointer: Bool = true) {
        selectedDisplayID = id
        focusedDisplayID = id
        splitDisplayID = nil
        showsAllDisplays = false
        updateSubscriptions()
        if bringsPointer { bringPointer(to: id) }
    }

    func selectNextDisplay() { stepDisplay(by: 1) }

    func selectPreviousDisplay() { stepDisplay(by: -1) }

    func toggleAllDisplays() {
        guard isConnected else { return }
        showsAllDisplays.toggle()
        updateSubscriptions()
    }

    /// The channel a view shows for this display and role, once subscribed.
    func requestKeyframe(on channel: UInt8) {
        guard isConnected else { return }
        connection.send(.requestKeyframe(channel: channel))
    }

    func channel(for displayID: UInt32, role: StreamKey.Role) -> UInt8? {
        subscriptions[StreamKey(displayID: displayID, role: role)]
    }

    func attach(_ renderer: VideoRenderer, to channel: UInt8) {
        router.attach(renderer, to: channel)
    }

    func detach(_ renderer: VideoRenderer) {
        router.detach(renderer)
    }

    func attachAmbient(_ sampler: AmbientSampler, to channel: UInt8) {
        router.attach(sampler, to: channel)
    }

    func detachAmbient(_ sampler: AmbientSampler) {
        router.detach(sampler)
    }

    /// ⌘V on this device: the Mac gets this device's clipboard first, then pastes it.
    func pasteFromDevice() {
        guard isConnected else { return }
        if let item = clipboard.read() { connection.send(.clipboard(item)) }
        Task { [weak self] in
            // The Mac injects keys ahead of its main queue, where the clipboard lands; give that a moment.
            try? await Task.sleep(for: .milliseconds(120))
            let vKey: UInt16 = 0x09
            self?.sendInput(.key(keyCode: vKey, isDown: true, modifiers: .command))
            self?.sendInput(.key(keyCode: vKey, isDown: false, modifiers: .command))
        }
    }

    func sendInput(_ event: InputEvent) {
        guard isConnected else { return }
        if case let .pointerMove(display, _, _) = event { drivenPointer = (display, .now) }
        connection.send(.input(event))
    }

    func setStreamsAudio(_ enabled: Bool) {
        streamsAudio = enabled
        defaults.set(enabled, forKey: MiragePreferences.Key.streamsAudio)
        if isConnected { connection.send(.setAudio(enabled: enabled)) }
    }

    func setUsesTouchMode(_ enabled: Bool) {
        usesTouchMode = enabled
        defaults.set(enabled, forKey: MiragePreferences.Key.usesTouchMode)
    }

    /// Adds a Mac display at this device's exact resolution, or removes it.
    func setMatchesDeviceResolution(_ enabled: Bool) {
        matchesDeviceResolution = enabled
        defaults.set(enabled, forKey: MiragePreferences.Key.matchesDeviceResolution)
        if !enabled, followsFocus { setFollowsFocus(false) }
        guard isConnected else { return }
        if enabled {
            requestVirtualDisplay()
        } else {
            requestedVirtualDisplay = false
            connection.send(.releaseVirtualDisplay)
        }
    }

    /// An external monitor on the iPad shows the next display, or the same one when there's only one.
    func externalScreenChanged(_ size: CGSize?) {
        externalScreenSize = size
        updateSubscriptions()
    }

    var externalDisplayID: UInt32? {
        guard externalScreenSize != nil, !displays.isEmpty else { return nil }
        let others = displays.filter { $0.id != selectedDisplayID }
        return (others.first ?? displays.first)?.id
    }

    func requestVirtualDisplay() {
        requestedVirtualDisplay = true
        connection.send(.requestVirtualDisplay(deviceDisplayRequest))
    }

    /// Brings the Mac's focused window onto this device's own display, sized to fill it, and shows that display.
    func moveFocusedWindowHere() {
        guard isConnected else { return }
        matchesDeviceResolution = true
        defaults.set(true, forKey: MiragePreferences.Key.matchesDeviceResolution)
        requestedVirtualDisplay = true
        connection.send(.moveFocusedWindow(deviceDisplayRequest))
        // A display made for this has the stage switch to it once it appears.
        if let own = displays.first(where: \.isVirtual) { pickDisplay(own.id) }
    }

    func setHidesMacScreen(_ hides: Bool) {
        hidesMacScreen = hides
        defaults.set(hides, forKey: MiragePreferences.Key.hidesMacScreen)
        if isConnected { connection.send(.setCurtain(drawn: hides)) }
    }

    /// Files dropped on a stream or picked from Files go to the Mac's Downloads; `urls` are copies this removes after.
    func sendFiles(_ urls: [URL]) {
        guard isConnected, !urls.isEmpty else { return }
        Task {
            for url in urls {
                let name = url.lastPathComponent
                show(notice: "Sending \(name) to the Mac…")
                do {
                    try await connection.sendFile(at: url, name: name)
                } catch {
                    show(notice: "Couldn't send \(name) to the Mac.")
                }
                OutgoingFile.discard(url)
            }
        }
    }

    /// Follows the Mac's focus onto this device's own display, which it turns on.
    func setFollowsFocus(_ enabled: Bool) {
        followsFocus = enabled
        defaults.set(enabled, forKey: MiragePreferences.Key.followsFocus)
        if enabled, !matchesDeviceResolution {
            matchesDeviceResolution = true
            defaults.set(true, forKey: MiragePreferences.Key.matchesDeviceResolution)
        }
        guard isConnected else { return }
        requestedVirtualDisplay = requestedVirtualDisplay || enabled
        connection.send(.followFocus(enabled ? deviceDisplayRequest : nil))
        if enabled, let own = displays.first(where: \.isVirtual) { pickDisplay(own.id) }
    }

    var deviceDisplayRequest: VirtualDisplayRequest {
        let profile = DeviceProfile.current()
        return VirtualDisplayRequest(pixelWidth: profile.screenPixelWidth, pixelHeight: profile.screenPixelHeight,
                                     scale: profile.screenScale, refreshRate: min(profile.maxFramesPerSecond, 120))
    }

    func displaysChanged(_ list: [DisplayInfo]) {
        let previous = Set(displays.map(\.id))
        displays = list
        // The virtual display just appeared: that's the one the user asked to see.
        if requestedVirtualDisplay, let virtual = list.first(where: { $0.isVirtual && !previous.contains($0.id) }) {
            selectedDisplayID = virtual.id
            showsAllDisplays = false
        } else if selectedDisplayID.map({ id in !list.contains { $0.id == id } }) ?? true {
            selectedDisplayID = (list.first(where: \.isMain) ?? list.first)?.id
        }
        if let split = splitDisplayID, !list.contains(where: { $0.id == split }) || split == selectedDisplayID { splitDisplayID = nil }
        updateSubscriptions()
    }

    /// Subscribes what's on screen now and unsubscribes the rest, so the Mac only encodes what's watched.
    func updateSubscriptions() {
        guard isConnected else { return }
        var wanted: [StreamKey] = []
        if showsAllDisplays {
            wanted += displays.map { StreamKey(displayID: $0.id, role: .thumbnail) }
        } else if let id = selectedDisplayID {
            wanted.append(StreamKey(displayID: id, role: .main))
            if let split = splitDisplay?.id { wanted.append(StreamKey(displayID: split, role: .main)) }
        }
        if let id = externalDisplayID { wanted.append(StreamKey(displayID: id, role: .external)) }

        for (key, channel) in subscriptions where !wanted.contains(key) {
            connection.send(.unsubscribe(channel: channel))
            subscriptions[key] = nil
        }
        let profile = DeviceProfile.current()
        for key in wanted where subscriptions[key] == nil {
            let channel = allocateChannel()
            let box: (Int, Int) = switch key.role {
            case .main: mainStreamBox(profile)
            case .thumbnail: (960, 600)
            case .external: (Int(externalScreenSize?.width ?? 3840), Int(externalScreenSize?.height ?? 2160))
            }
            subscriptions[key] = channel
            connection.send(.subscribe(StreamRequest(channel: channel, displayID: key.displayID, maxPixelWidth: box.0,
                                                     maxPixelHeight: box.1, maxFramesPerSecond: profile.maxFramesPerSecond,
                                                     isThumbnail: key.role == .thumbnail)))
        }
    }

    /// A fresh channel per subscription, so stray packets from an old stream never reach a new view.
    private func allocateChannel() -> UInt8 {
        let used = Set(subscriptions.values)
        repeat { nextChannel &+= 1 } while used.contains(nextChannel)
        return nextChannel
    }

    private func stepDisplay(by offset: Int) {
        guard isConnected, !displays.isEmpty else { return }
        let index = displays.firstIndex { $0.id == selectedDisplayID } ?? 0
        let next = (index + offset + displays.count) % displays.count
        selectDisplay(displays[next].id)
    }
}
