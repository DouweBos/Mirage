// Streaming/StreamGeometry.swift
// MirageKit

import Foundation

public nonisolated enum StreamGeometry {
    /// The largest size with the display's aspect ratio that fits the box and the scale; even, as encoders want.
    public static func fit(width: Int, height: Int, maxWidth: Int, maxHeight: Int, scale: Double = 1) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (0, 0) }
        let factor = min(Double(maxWidth) / Double(width), Double(maxHeight) / Double(height), 1) * min(max(scale, 0.1), 1)
        func even(_ value: Double) -> Int { max(2, Int(value / 2) * 2) }
        return (even(Double(width) * factor), even(Double(height) * factor))
    }

    /// Maps a point in a view to the normalized position on a display shown aspect-fit inside it, or nil outside it.
    public static func normalizedPoint(x: Double, y: Double, viewWidth: Double, viewHeight: Double,
                                       contentAspect: Double) -> (x: Double, y: Double)? {
        guard viewWidth > 0, viewHeight > 0, contentAspect > 0 else { return nil }
        var contentWidth = viewWidth
        var contentHeight = viewWidth / contentAspect
        if contentHeight > viewHeight {
            contentHeight = viewHeight
            contentWidth = viewHeight * contentAspect
        }
        let nx = (x - (viewWidth - contentWidth) / 2) / contentWidth
        let ny = (y - (viewHeight - contentHeight) / 2) / contentHeight
        guard (0...1).contains(nx), (0...1).contains(ny) else { return nil }
        return (nx, ny)
    }
}
