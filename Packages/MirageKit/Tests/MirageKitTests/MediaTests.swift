// MediaTests.swift
// MirageKitTests

import Foundation
import Testing
@testable import MirageKit

struct PacketTests {
    @Test func videoPacketRoundTrips() throws {
        let packet = VideoPacket(channel: 2, codec: .hevc, isKeyframe: true, sequence: 99, timestamp: 1_234_567_890,
                                 width: 2732, height: 2048, parameterSets: [Data([1, 2]), Data([3]), Data([4, 5, 6])],
                                 data: Data(repeating: 9, count: 5000))
        #expect(try VideoPacket(decoding: packet.encoded()) == packet)
    }

    @Test func truncatedVideoPacketThrows() throws {
        let packet = VideoPacket(channel: 0, codec: .h264, isKeyframe: true, sequence: 1, timestamp: 1, width: 2, height: 2,
                                 parameterSets: [Data(repeating: 1, count: 40)], data: Data())
        #expect(throws: MirageError.corruptStream) { try VideoPacket(decoding: packet.encoded().prefix(30)) }
    }

    @Test func audioPacketRoundTrips() throws {
        let packet = AudioPacket(sampleRate: 48_000, channelCount: 2, timestamp: 42, samples: Data(repeating: 7, count: 1920))
        let decoded = try AudioPacket(decoding: packet.encoded())
        #expect(decoded == packet)
        #expect(decoded.frameCount == 480)
    }
}

struct StreamGeometryTests {
    @Test func fitsTheBoxKeepingAspectAndEvenSizes() {
        #expect(StreamGeometry.fit(width: 5120, height: 2880, maxWidth: 2732, maxHeight: 2048) == (2732, 1536))
        #expect(StreamGeometry.fit(width: 1920, height: 1080, maxWidth: 4000, maxHeight: 4000) == (1920, 1080))
        #expect(StreamGeometry.fit(width: 1920, height: 1080, maxWidth: 4000, maxHeight: 4000, scale: 0.5) == (960, 540))
        #expect(StreamGeometry.fit(width: 1001, height: 999, maxWidth: 4000, maxHeight: 4000) == (1000, 998))
    }

    @Test func mapsViewPointsIntoTheLetterboxedDisplay() throws {
        // A 16:9 display in a 4:3 view has bars above and below.
        let center = try #require(StreamGeometry.normalizedPoint(x: 400, y: 300, viewWidth: 800, viewHeight: 600, contentAspect: 16.0 / 9))
        #expect(abs(center.x - 0.5) < 0.0001 && abs(center.y - 0.5) < 0.0001)
        #expect(StreamGeometry.normalizedPoint(x: 400, y: 10, viewWidth: 800, viewHeight: 600, contentAspect: 16.0 / 9) == nil)
        let corner = try #require(StreamGeometry.normalizedPoint(x: 0, y: 75, viewWidth: 800, viewHeight: 600, contentAspect: 16.0 / 9))
        #expect(abs(corner.x) < 0.0001 && abs(corner.y) < 0.0001)
    }
}

struct MomentumScrollerTests {
    @Test func coastsAndComesToRest() {
        var scroller = MomentumScroller(velocityX: 0, velocityY: 2000)
        var total = 0.0
        var steps = 0
        while let delta = scroller.step(interval: 1.0 / 60) {
            total += delta.dy
            steps += 1
            #expect(steps < 600)
        }
        // The integral of 2000·0.0036^t to infinity is about 354 points.
        #expect(total > 300 && total < 360)
        #expect(scroller.isFinished)
    }

    @Test func slowReleaseDoesNotCoast() {
        var scroller = MomentumScroller(velocityX: 5, velocityY: 5)
        #expect(scroller.step(interval: 1.0 / 60) == nil)
    }
}

struct MacKeyCodeTests {
    @Test func mapsCommonKeys() {
        #expect(MacKeyCode.fromHIDUsage(0x04) == 0x00) // a
        #expect(MacKeyCode.fromHIDUsage(0x1D) == 0x06) // z
        #expect(MacKeyCode.fromHIDUsage(0x14) == 0x0C) // q
        #expect(MacKeyCode.fromHIDUsage(0x1E) == 0x12) // 1
        #expect(MacKeyCode.fromHIDUsage(0x27) == 0x1D) // 0
        #expect(MacKeyCode.fromHIDUsage(0x2B) == MacKeyCode.tab)
        #expect(MacKeyCode.fromHIDUsage(0x50) == 0x7B) // left arrow
        #expect(MacKeyCode.fromHIDUsage(0xE3) == MacKeyCode.command)
        #expect(MacKeyCode.fromHIDUsage(0x3A) == 0x7A) // F1
        #expect(MacKeyCode.fromHIDUsage(0x99) == nil)
    }

    @Test func knowsModifiers() {
        #expect(MacKeyCode.modifier(for: MacKeyCode.rightCommand) == .command)
        #expect(MacKeyCode.modifier(for: MacKeyCode.option) == .option)
        #expect(MacKeyCode.modifier(for: 0x00) == nil)
    }

    @Test func typesCharactersOnAUSKeyboard() {
        #expect(MacKeyCode.forCharacter("c")! == (0x08, false))
        #expect(MacKeyCode.forCharacter("C")! == (0x08, true))
        #expect(MacKeyCode.forCharacter("{")! == (0x21, true))
        #expect(MacKeyCode.forCharacter("1")! == (0x12, false))
        #expect(MacKeyCode.forCharacter("é") == nil)
    }
}
