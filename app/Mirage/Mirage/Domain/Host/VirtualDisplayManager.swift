// Domain/Host/VirtualDisplayManager.swift
// Mirage
//
// An extra Mac display at the client's exact resolution, so nothing is scaled or letterboxed. One per session, gone when it ends.

#if os(macOS)
import CoreGraphics
import MirageKit

final class VirtualDisplayManager {
    /// Marks Mirage's displays so the display list can tell them apart.
    static let vendorID: UInt32 = 0x4D49 // "MI"
    private var display: CGVirtualDisplay?
    /// Each device gets its own serial, or macOS mixes up their arrangements.
    private static var nextSerial: UInt32 = 1

    var displayID: CGDirectDisplayID? { display?.displayID }

    static func isVirtual(_ id: CGDirectDisplayID) -> Bool {
        CGDisplayVendorNumber(id) == vendorID
    }

    @discardableResult
    func create(for request: VirtualDisplayRequest, clientName: String) -> CGDirectDisplayID? {
        releaseAll()
        let scale = max(1, request.scale.rounded())
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.queue = .main
        descriptor.name = "Mirage – \(clientName)"
        descriptor.maxPixelsWide = UInt32(request.pixelWidth)
        descriptor.maxPixelsHigh = UInt32(request.pixelHeight)
        // An iPad's ~264 ppi; macOS uses it to pick a sensible default scaling.
        let millimetersPerPixel = 25.4 / 264
        descriptor.sizeInMillimeters = CGSize(width: Double(request.pixelWidth) * millimetersPerPixel,
                                              height: Double(request.pixelHeight) * millimetersPerPixel)
        descriptor.vendorID = Self.vendorID
        descriptor.productID = 0x0001
        descriptor.serialNum = Self.nextSerial
        Self.nextSerial &+= 1
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { return nil }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = scale > 1 ? 1 : 0
        // HiDPI modes are in points; the backing store is `scale` times larger.
        settings.modes = [CGVirtualDisplayMode(width: UInt(Double(request.pixelWidth) / scale),
                                               height: UInt(Double(request.pixelHeight) / scale),
                                               refreshRate: Double(request.refreshRate))]
        guard display.apply(settings) else { return nil }
        self.display = display
        return display.displayID
    }

    func releaseAll() {
        display = nil
    }
}
#endif
