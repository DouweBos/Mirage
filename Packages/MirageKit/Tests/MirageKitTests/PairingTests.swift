// PairingTests.swift
// MirageKitTests

import Foundation
import Testing
@testable import MirageKit

struct PairingCodeTests {
    @Test func acceptsSixDigitsWithSpaces() {
        #expect(PairingCode("123 456")?.digits == "123456")
        #expect(PairingCode("12345") == nil)
        #expect(PairingCode("12345a") == nil)
        #expect(PairingCode("١٢٣٤٥٦") == nil)
    }

    @Test func randomCodesAreSixDigits() {
        for _ in 0..<100 {
            #expect(PairingCode.random().digits.count == PairingCode.length)
        }
    }

    @Test func matchesOnlyTheSameDigits() throws {
        let code = try #require(PairingCode("004217"))
        #expect(code.matches("004 217"))
        #expect(!code.matches("004218"))
        #expect(!code.matches(""))
        #expect(code.description == "004 217")
    }
}

struct WakeOnLANTests {
    @Test func buildsTheMagicPacket() throws {
        let packet = try #require(WakeOnLAN.magicPacket(macAddress: "a4:83:e7:01:02:ff"))
        #expect(packet.count == 102)
        #expect(packet.prefix(6) == Data(repeating: 0xFF, count: 6))
        #expect(Array(packet.suffix(6)) == [0xA4, 0x83, 0xE7, 0x01, 0x02, 0xFF])
    }

    @Test func rejectsAMalformedAddress() {
        #expect(WakeOnLAN.magicPacket(macAddress: "a4:83:e7") == nil)
        #expect(WakeOnLAN.magicPacket(macAddress: "zz:83:e7:01:02:ff") == nil)
    }
}
