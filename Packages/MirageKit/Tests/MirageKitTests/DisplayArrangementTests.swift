// DisplayArrangementTests.swift
// MirageKit

import Testing
@testable import MirageKit

struct DisplayArrangementTests {
    /// A laptop with an ultrawide to its right, top edges aligned.
    let laptop = DisplayInfo(id: 1, name: "Built-in", pixelWidth: 3024, pixelHeight: 1964,
                             frame: DisplayFrame(x: 0, y: 0, width: 1512, height: 982))
    let ultrawide = DisplayInfo(id: 2, name: "UltraWide", pixelWidth: 3440, pixelHeight: 1440,
                                frame: DisplayFrame(x: 1512, y: 0, width: 3440, height: 1440))
    var displays: [DisplayInfo] { [laptop, ultrawide] }

    @Test func locatesThePointerOnItsDisplay() throws {
        let position = try #require(DisplayArrangement.locate(x: 1512 + 1720, y: 720, in: displays))
        #expect(position.display == 2)
        #expect(abs(position.x - 0.5) < 0.001)
        #expect(abs(position.y - 0.5) < 0.001)
        #expect(DisplayArrangement.locate(x: -10, y: 10, in: displays) == nil)
    }

    @Test func crossesToTheNeighbouringDisplay() throws {
        let landing = try #require(DisplayArrangement.crossing(from: laptop, edge: .right, at: 0.5, in: displays))
        #expect(landing.display == 2)
        #expect(landing.x < 0.01)
        // Halfway down the laptop is 491 points down the ultrawide.
        #expect(abs(landing.y - 491.0 / 1440) < 0.001)
    }

    @Test func stopsAtTheOuterEdge() {
        #expect(DisplayArrangement.crossing(from: laptop, edge: .left, at: 0.5, in: displays) == nil)
        #expect(DisplayArrangement.crossing(from: ultrawide, edge: .bottom, at: 0.5, in: displays) == nil)
    }

    @Test func aMisalignedEdgeLandsOnTheNearestPartOfItsNeighbour() throws {
        // Below the laptop's bottom edge: the pointer lands at the laptop's bottom rather than stopping.
        let landing = try #require(DisplayArrangement.crossing(from: ultrawide, edge: .left, at: 0.9, in: displays))
        #expect(landing.display == 1)
        #expect(landing.x > 0.99)
        #expect(landing.y > 0.99)
    }

    @Test func aDisplayOnlyTouchingACornerIsNotANeighbour() {
        let diagonal = DisplayInfo(id: 3, name: "Diagonal", pixelWidth: 1000, pixelHeight: 1000,
                                   frame: DisplayFrame(x: -1000, y: 982, width: 1000, height: 1000))
        #expect(DisplayArrangement.crossing(from: laptop, edge: .left, at: 0.99, in: displays + [diagonal]) == nil)
    }

    @Test func oldHostsWithoutFramesNeverCross() {
        let bare = DisplayInfo(id: 3, name: "Old", pixelWidth: 100, pixelHeight: 100)
        #expect(DisplayArrangement.crossing(from: bare, edge: .right, at: 0.5, in: [bare, ultrawide]) == nil)
    }
}
