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

    public init(id: UInt32, name: String, pixelWidth: Int, pixelHeight: Int, refreshRate: Int = 60,
                isMain: Bool = false, isVirtual: Bool = false) {
        self.id = id
        self.name = name
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.isMain = isMain
        self.isVirtual = isVirtual
    }

    public var aspectRatio: Double {
        pixelHeight == 0 ? 0 : Double(pixelWidth) / Double(pixelHeight)
    }

    public var resolutionDescription: String { "\(pixelWidth) × \(pixelHeight)" }
}
