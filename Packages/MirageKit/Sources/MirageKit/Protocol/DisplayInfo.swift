// Protocol/DisplayInfo.swift
// MirageKit

import Foundation

/// One of the host's displays, as the client lists it.
public nonisolated struct DisplayInfo: Codable, Hashable, Identifiable, Sendable {
    public let id: UInt32
    public var name: String
    /// Size in pixels, not points.
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var refreshRate: Int
    public var isMain: Bool
    /// A display Mirage created at the client's resolution, gone when the session ends.
    public var isVirtual: Bool
    /// Where it sits in the Mac's arrangement, in points with y down; nil from a host that doesn't say.
    public var frame: DisplayFrame?

    public init(id: UInt32, name: String, pixelWidth: Int, pixelHeight: Int, refreshRate: Int = 60,
                isMain: Bool = false, isVirtual: Bool = false, frame: DisplayFrame? = nil) {
        self.id = id
        self.name = name
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.isMain = isMain
        self.isVirtual = isVirtual
        self.frame = frame
    }

    public var aspectRatio: Double {
        pixelHeight == 0 ? 0 : Double(pixelWidth) / Double(pixelHeight)
    }

    public var resolutionDescription: String { "\(pixelWidth) × \(pixelHeight)" }
}

/// A display's rectangle in the Mac's global coordinates: points, origin top left of the main display, y down.
public nonisolated struct DisplayFrame: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
}

/// Where the Mac's pointer is: a display and a normalized position on it.
public nonisolated struct PointerPosition: Codable, Hashable, Sendable {
    public var display: UInt32
    public var x: Double
    public var y: Double

    public init(display: UInt32, x: Double, y: Double) {
        self.display = display
        self.x = x
        self.y = y
    }
}
