// Protocol/WireMessage.swift
// MirageKit
//
// Control messages between host and client, sealed by the session's `SecureChannel`.
// Video and audio travel as their own binary frame kinds.

import Foundation

public nonisolated enum WireMessage: Codable, Hashable, Sendable {
    // Pairing (`PasskeyProof`): each round both commit, then both reveal, the client first.
    case pairCommit(round: Int, commitment: Data)
    case pairReveal(round: Int, nonce: Data)
    /// The client checked every round; both sides now trust each other.
    case pairConfirm

    // Client to host
    case hello(ClientInfo)
    case subscribe(StreamRequest)
    case unsubscribe(channel: UInt8)
    case requestKeyframe(channel: UInt8)
    case input(InputEvent)
    case setAudio(enabled: Bool)
    /// Blacks out the Mac's own monitors while connected, so nobody at the Mac sees the screen.
    case setCurtain(drawn: Bool)
    case requestVirtualDisplay(VirtualDisplayRequest)
    case releaseVirtualDisplay
    /// Moves the Mac's focused window onto the client's own display (made for the request if missing), filling it.
    case moveFocusedWindow(VirtualDisplayRequest)
    /// A piece of a file dropped on the client, saved to the Mac's Downloads once all of it has arrived.
    case fileChunk(FileChunk)
    /// Keeps moving whichever window has focus onto the client's own display; nil stops.
    case followFocus(VirtualDisplayRequest?)

    // Host to client
    case welcome(HostInfo)
    case displays([DisplayInfo])
    case streamStarted(StreamDescription)
    case streamEnded(channel: UInt8, reason: String?)
    /// Something the user should know, e.g. a permission the Mac still needs.
    case notice(String)
    /// Where the Mac's pointer went, whoever moved it, so the client can follow it.
    case pointer(PointerPosition)

    // Either way
    case clipboard(ClipboardItem)
    /// Round-trip probe; the peer echoes `sentAt` back in `pong`.
    case ping(sentAt: Double)
    case pong(sentAt: Double)
    case goodbye
}

public nonisolated struct ClientInfo: Codable, Hashable, Sendable {
    public var deviceName: String
    public var screenPixelWidth: Int
    public var screenPixelHeight: Int
    public var screenScale: Double
    /// 120 on ProMotion screens.
    public var maxFramesPerSecond: Int
    /// Preferred first; the host picks the first it can encode.
    public var codecs: [VideoPacket.Codec]

    public init(deviceName: String, screenPixelWidth: Int, screenPixelHeight: Int, screenScale: Double, maxFramesPerSecond: Int,
                codecs: [VideoPacket.Codec] = [.hevc, .h264]) {
        self.deviceName = deviceName
        self.screenPixelWidth = screenPixelWidth
        self.screenPixelHeight = screenPixelHeight
        self.screenScale = screenScale
        self.maxFramesPerSecond = maxFramesPerSecond
        self.codecs = codecs
    }
}

public nonisolated struct HostInfo: Codable, Hashable, Sendable {
    public var hostName: String
    /// For Wake-on-LAN once the Mac sleeps.
    public var macAddresses: [String]
    public var canCaptureScreen: Bool
    public var canControlInput: Bool

    public init(hostName: String, macAddresses: [String], canCaptureScreen: Bool, canControlInput: Bool) {
        self.hostName = hostName
        self.macAddresses = macAddresses
        self.canCaptureScreen = canCaptureScreen
        self.canControlInput = canControlInput
    }
}

/// Asks the host to stream a display into a box of at most this many pixels.
public nonisolated struct StreamRequest: Codable, Hashable, Sendable {
    public var channel: UInt8
    public var displayID: UInt32
    public var maxPixelWidth: Int
    public var maxPixelHeight: Int
    public var maxFramesPerSecond: Int
    /// Thumbnails in the all-displays view skip adaptation and stay small.
    public var isThumbnail: Bool

    public init(channel: UInt8, displayID: UInt32, maxPixelWidth: Int, maxPixelHeight: Int, maxFramesPerSecond: Int,
                isThumbnail: Bool = false) {
        self.channel = channel
        self.displayID = displayID
        self.maxPixelWidth = maxPixelWidth
        self.maxPixelHeight = maxPixelHeight
        self.maxFramesPerSecond = maxFramesPerSecond
        self.isThumbnail = isThumbnail
    }
}

public nonisolated struct StreamDescription: Codable, Hashable, Sendable {
    public var channel: UInt8
    public var displayID: UInt32
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var framesPerSecond: Int

    public init(channel: UInt8, displayID: UInt32, pixelWidth: Int, pixelHeight: Int, framesPerSecond: Int) {
        self.channel = channel
        self.displayID = displayID
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.framesPerSecond = framesPerSecond
    }
}

/// Files go in pieces small enough not to hold up video; the last piece ends at `totalSize`.
public nonisolated struct FileChunk: Codable, Hashable, Sendable {
    public static let maximumLength = 1 << 20

    public var transfer: UUID
    public var name: String
    public var offset: UInt64
    public var totalSize: UInt64
    public var data: Data

    public init(transfer: UUID, name: String, offset: UInt64, totalSize: UInt64, data: Data) {
        self.transfer = transfer
        self.name = name
        self.offset = offset
        self.totalSize = totalSize
        self.data = data
    }

    public var isLast: Bool { offset + UInt64(data.count) >= totalSize }
}

public nonisolated struct VirtualDisplayRequest: Codable, Hashable, Sendable {
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var scale: Double
    public var refreshRate: Int

    public init(pixelWidth: Int, pixelHeight: Int, scale: Double, refreshRate: Int) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.scale = scale
        self.refreshRate = refreshRate
    }
}

public nonisolated enum ClipboardItem: Codable, Hashable, Sendable {
    case text(String)
    case png(Data)

    /// Larger images aren't worth stalling the stream for.
    public static let maxImageBytes = 8 * 1024 * 1024
}
