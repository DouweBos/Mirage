// Gallery/GalleryDesktop.swift
// Mirage
//
// A believable Mac desktop at a display's aspect ratio, standing in for video in the gallery.
// Fixture imagery, not UI: its colors imitate a Mac, so they don't come from `Theme`.

#if DEBUG && os(iOS)
import MirageKit
import UIKit

enum GalleryDesktop {
    static func image(for display: DisplayInfo) -> CGImage? {
        let width: CGFloat = 1600
        let height = (width / max(display.aspectRatio, 0.1)).rounded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            let cg = context.cgContext
            wallpaper(cg, width: width, height: height, seed: CGFloat(display.id % 5))
            menuBar(cg, width: width)
            window(cg, frame: CGRect(x: width * 0.07, y: height * 0.12, width: width * 0.55, height: height * 0.62),
                   title: display.name, dark: false)
            window(cg, frame: CGRect(x: width * 0.5, y: height * 0.3, width: width * 0.42, height: height * 0.48),
                   title: "Terminal", dark: true)
            dock(cg, width: width, height: height)
        }
        return image.cgImage
    }

    private static func wallpaper(_ cg: CGContext, width: CGFloat, height: CGFloat, seed: CGFloat) {
        let colors = [UIColor(hue: 0.62 + seed * 0.03, saturation: 0.55, brightness: 0.55, alpha: 1).cgColor,
                      UIColor(hue: 0.78 + seed * 0.03, saturation: 0.45, brightness: 0.85, alpha: 1).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
    }

    private static func menuBar(_ cg: CGContext, width: CGFloat) {
        cg.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: width, height: 26))
        cg.setFillColor(UIColor(white: 0.1, alpha: 0.8).cgColor)
        for (index, item) in [16, 46, 44, 52, 40].enumerated() {
            cg.fill(CGRect(x: 20 + CGFloat(index) * 64, y: 9, width: CGFloat(item), height: 8))
        }
    }

    private static func window(_ cg: CGContext, frame: CGRect, title: String, dark: Bool) {
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: 12), blur: 40, color: UIColor(white: 0, alpha: 0.35).cgColor)
        cg.setFillColor(UIColor(white: dark ? 0.12 : 0.97, alpha: 1).cgColor)
        cg.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 12).cgPath)
        cg.fillPath()
        cg.restoreGState()
        for (index, color) in [UIColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            cg.setFillColor(color.cgColor)
            cg.fillEllipse(in: CGRect(x: frame.minX + 16 + CGFloat(index) * 20, y: frame.minY + 14, width: 12, height: 12))
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: UIColor(white: dark ? 0.8 : 0.25, alpha: 1)
        ]
        (title as NSString).draw(at: CGPoint(x: frame.minX + 92, y: frame.minY + 11), withAttributes: attributes)
        let lineColor = dark ? UIColor.systemGreen.withAlphaComponent(0.8) : UIColor(white: 0.75, alpha: 1)
        cg.setFillColor(lineColor.cgColor)
        let inset = dark ? frame.minX + 20 : frame.minX + frame.width * 0.28
        if !dark {
            cg.setFillColor(UIColor(white: 0.92, alpha: 1).cgColor)
            cg.fill(CGRect(x: frame.minX, y: frame.minY + 40, width: frame.width * 0.24, height: frame.height - 52))
            cg.setFillColor(lineColor.cgColor)
        }
        var y = frame.minY + 60
        var row = 0
        while y < frame.maxY - 24 {
            let length = (frame.maxX - inset - 24) * [0.9, 0.6, 0.75, 0.4, 0.82][row % 5]
            cg.fill(CGRect(x: inset, y: y, width: length, height: 8))
            y += 22
            row += 1
        }
    }

    private static func dock(_ cg: CGContext, width: CGFloat, height: CGFloat) {
        let icons = 9
        let size: CGFloat = 48
        let dockWidth = CGFloat(icons) * (size + 10) + 14
        let frame = CGRect(x: (width - dockWidth) / 2, y: height - size - 30, width: dockWidth, height: size + 18)
        cg.setFillColor(UIColor(white: 1, alpha: 0.3).cgColor)
        cg.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 18).cgPath)
        cg.fillPath()
        for index in 0..<icons {
            cg.setFillColor(UIColor(hue: CGFloat(index) / CGFloat(icons), saturation: 0.55, brightness: 0.9, alpha: 1).cgColor)
            let icon = CGRect(x: frame.minX + 12 + CGFloat(index) * (size + 10), y: frame.minY + 9, width: size, height: size)
            cg.addPath(UIBezierPath(roundedRect: icon, cornerRadius: 11).cgPath)
            cg.fillPath()
        }
    }
}
#endif
