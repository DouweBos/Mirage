// Streaming/StreamSettings.swift
// MirageKit

import Foundation

/// What the host encodes: the client asks, the bitrate policy adjusts.
public nonisolated struct StreamSettings: Codable, Hashable, Sendable {
    public enum Codec: String, Codable, Sendable { case hevc, h264 }

    public var codec: Codec
    public var framesPerSecond: Int
    /// Fraction of the display's native resolution, 0.5...1.
    public var resolutionScale: Double
    public var bitrate: Int
    public var streamsAudio: Bool

    public init(codec: Codec = .hevc, framesPerSecond: Int = 60, resolutionScale: Double = 1,
                bitrate: Int = 40_000_000, streamsAudio: Bool = false) {
        self.codec = codec
        self.framesPerSecond = framesPerSecond
        self.resolutionScale = resolutionScale
        self.bitrate = bitrate
        self.streamsAudio = streamsAudio
    }
}
