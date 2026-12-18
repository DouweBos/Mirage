// MessageFramerTests.swift
// MirageKitTests

import Foundation
import Testing
@testable import MirageKit

struct MessageFramerTests {
    @Test func roundTripsAControlMessage() throws {
        let message = WireMessage.hello(ClientInfo(deviceName: "iPad", screenPixelWidth: 2732, screenPixelHeight: 2048, screenScale: 2, maxFramesPerSecond: 120))
        var framer = MessageFramer()
        let frames = try framer.append(MessageFramer.encode(try .control(message)))
        #expect(frames.count == 1)
        #expect(try frames[0].message() == message)
    }

    @Test func reassemblesFramesSplitAcrossChunks() throws {
        let video = Frame(kind: .video, payload: Data(repeating: 7, count: 1000))
        let control = try Frame.control(.unsubscribe(channel: 2))
        let stream = MessageFramer.encode(video) + MessageFramer.encode(control)
        var framer = MessageFramer()
        var received: [Frame] = []
        for offset in stride(from: 0, to: stream.count, by: 37) {
            received += try framer.append(stream[offset..<min(offset + 37, stream.count)])
        }
        #expect(received == [video, control])
    }

    @Test func rejectsAnUnknownKind() {
        var framer = MessageFramer()
        #expect(throws: MirageError.corruptStream) { try framer.append(Data([9, 0, 0, 0, 0])) }
    }

    @Test func rejectsAnOversizedLength() {
        var framer = MessageFramer()
        #expect(throws: MirageError.corruptStream) { try framer.append(Data([1, 0xFF, 0xFF, 0xFF, 0xFF])) }
    }

    @Test func videoFrameIsNotAMessage() {
        #expect(throws: MirageError.unexpectedFrame) { try Frame(kind: .video, payload: Data()).message() }
    }
}
