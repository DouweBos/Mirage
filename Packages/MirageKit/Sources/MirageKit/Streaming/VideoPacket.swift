// Streaming/VideoPacket.swift
// MirageKit

import Foundation

/// One encoded frame of one stream. Keyframes carry the codec's parameter sets, so a client can start
/// (or recover) from any of them.
public nonisolated struct VideoPacket: Hashable, Sendable {
    public enum Codec: UInt8, Codable, Sendable { case hevc = 0, h264 = 1 }

    public var channel: UInt8
    public var codec: Codec
    public var isKeyframe: Bool
    /// Counts encoded frames; a gap means the host dropped frames to keep latency down.
    public var sequence: UInt32
    /// Presentation time in microseconds on the host's clock.
    public var timestamp: UInt64
    public var width: UInt16
    public var height: UInt16
    /// VPS/SPS/PPS (HEVC) or SPS/PPS (H.264), on keyframes only.
    public var parameterSets: [Data]
    /// Length-prefixed NAL units, as VideoToolbox produces them.
    public var data: Data

    public init(channel: UInt8, codec: Codec, isKeyframe: Bool, sequence: UInt32, timestamp: UInt64, width: UInt16,
                height: UInt16, parameterSets: [Data] = [], data: Data) {
        self.channel = channel
        self.codec = codec
        self.isKeyframe = isKeyframe
        self.sequence = sequence
        self.timestamp = timestamp
        self.width = width
        self.height = height
        self.parameterSets = parameterSets
        self.data = data
    }

    public func encoded() -> Data {
        var writer = ByteWriter(capacity: 24 + data.count + parameterSets.reduce(0) { $0 + $1.count + 2 })
        writer.write(channel)
        writer.write(codec.rawValue)
        writer.write(UInt8(isKeyframe ? 1 : 0))
        writer.write(UInt8(parameterSets.count))
        writer.write(sequence)
        writer.write(timestamp)
        writer.write(width)
        writer.write(height)
        for set in parameterSets {
            writer.write(UInt16(set.count))
            writer.write(set)
        }
        writer.write(data)
        return writer.data
    }

    public init(decoding bytes: Data) throws {
        var reader = ByteReader(bytes)
        channel = try reader.read()
        guard let codec = Codec(rawValue: try reader.read()) else { throw MirageError.corruptStream }
        self.codec = codec
        isKeyframe = try reader.read(UInt8.self) == 1
        let setCount: UInt8 = try reader.read()
        sequence = try reader.read()
        timestamp = try reader.read()
        width = try reader.read()
        height = try reader.read()
        parameterSets = try (0..<setCount).map { _ in try reader.read(count: Int(try reader.read(UInt16.self))) }
        data = reader.readRest()
    }
}

/// Interleaved 16-bit PCM, small enough uncompressed on a LAN and free of codec latency.
public nonisolated struct AudioPacket: Hashable, Sendable {
    public var sampleRate: UInt32
    public var channelCount: UInt8
    public var timestamp: UInt64
    public var samples: Data

    public init(sampleRate: UInt32, channelCount: UInt8, timestamp: UInt64, samples: Data) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.timestamp = timestamp
        self.samples = samples
    }

    public var frameCount: Int { channelCount == 0 ? 0 : samples.count / (2 * Int(channelCount)) }

    public func encoded() -> Data {
        var writer = ByteWriter(capacity: 13 + samples.count)
        writer.write(sampleRate)
        writer.write(channelCount)
        writer.write(timestamp)
        writer.write(samples)
        return writer.data
    }

    public init(decoding bytes: Data) throws {
        var reader = ByteReader(bytes)
        sampleRate = try reader.read()
        channelCount = try reader.read()
        timestamp = try reader.read()
        samples = reader.readRest()
    }
}
