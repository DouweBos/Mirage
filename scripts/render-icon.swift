// Renders Mirage's app icon into app/Mirage/Mirage/AppIcon.icon (Icon Composer bundle).
// Usage: swift scripts/render-icon.swift [output .icon path]
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Appearance {
    let name: String
    let background: (top: String, bottom: String)
    let glyph: String
}

let light = Appearance(name: "light", background: ("#818CF8", "#4338CA"), glyph: "#FFFFFF")
let dark = Appearance(name: "dark", background: ("#312E81", "#1E1B4B"), glyph: "#A5B4FC")
let gradientAngle: CGFloat = 20 // degrees off vertical, top-left → bottom-right

// MARK: - Glyph (designed on the 1024 macOS grid, y down, body at 100...924)

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// A wave across the glyph, like heat shimmer on a road.
func shimmer(y: CGFloat, from x0: CGFloat, to x1: CGFloat, amplitude: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let waves = 3
    let step = (x1 - x0) / CGFloat(waves)
    p.move(to: point(x0, y))
    for i in 0..<waves {
        let start = x0 + CGFloat(i) * step
        p.addCurve(to: point(start + step, y), control1: point(start + step * 0.35, y - amplitude),
                   control2: point(start + step * 0.65, y + amplitude))
    }
    return p
}

/// A display floating over shimmering lines: the Mac's screen, seen somewhere else.
func glyph() -> CGPath {
    let screen = CGPath(roundedRect: CGRect(x: 232, y: 196, width: 560, height: 370), cornerWidth: 56, cornerHeight: 56, transform: nil)
    let glyph = CGMutablePath()
    glyph.addPath(screen.copy(strokingWithWidth: 56, lineCap: .round, lineJoin: .round, miterLimit: 10))
    let lines: [(y: CGFloat, inset: CGFloat, width: CGFloat)] = [(664, 232, 44), (740, 302, 36), (808, 372, 28)]
    for line in lines {
        let wave = shimmer(y: line.y, from: line.inset, to: 1024 - line.inset, amplitude: 34)
        glyph.addPath(wave.copy(strokingWithWidth: line.width, lineCap: .round, lineJoin: .round, miterLimit: 10))
    }
    return glyph
}
// MARK: - Output

func rgb(_ hex: String) -> [CGFloat] {
    var v: UInt64 = 0
    Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return [CGFloat((v >> 16) & 0xFF) / 255, CGFloat((v >> 8) & 0xFF) / 255, CGFloat(v & 0xFF) / 255]
}

func color(_ hex: String) -> CGColor {
    let c = rgb(hex)
    return CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1)
}

/// Icon Composer's canvas is the icon body, so the 824 grid body is scaled up to fill 1024.
func writeGlyph(_ appearance: Appearance, to url: URL) throws {
    let size = 1024
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale: CGFloat = 1024 / 824
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: scale, y: -scale)
    ctx.translateBy(x: -512, y: -512)
    ctx.addPath(glyph())
    ctx.setFillColor(color(appearance.glyph))
    ctx.fillPath()

    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

func srgbString(_ hex: String) -> String {
    "srgb:" + (rgb(hex) + [1]).map { String(format: "%.5f", $0) }.joined(separator: ",")
}

func fill(_ appearance: Appearance) -> [String: Any] {
    let dx = 0.5 * sin(gradientAngle * .pi / 180)
    // Decimal keeps the JSON free of float noise.
    func coord(_ v: CGFloat) -> NSDecimalNumber { NSDecimalNumber(string: String(format: "%.3f", v)) }
    return ["linear-gradient": [srgbString(appearance.background.top), srgbString(appearance.background.bottom)],
            "orientation": ["start": ["x": coord(0.5 - dx), "y": 0], "stop": ["x": coord(0.5 + dx), "y": 1]]]
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let bundle = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : root.appendingPathComponent("app/Mirage/Mirage/AppIcon.icon")
let assets = bundle.appendingPathComponent("Assets")
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

for appearance in [light, dark] {
    try writeGlyph(appearance, to: assets.appendingPathComponent("glyph-\(appearance.name).png"))
}

let icon: [String: Any] = [
    "fill-specializations": [["value": fill(light)], ["appearance": "dark", "value": fill(dark)]],
    "groups": [[
        "layers": [[
            "name": "glyph",
            "glass": false,
            "image-name-specializations": [["value": "glyph-light.png"], ["appearance": "dark", "value": "glyph-dark.png"]],
        ]],
        "shadow": ["kind": "neutral", "opacity": 0.5],
        "specular": false,
        "translucency": ["enabled": false, "value": 0.5],
    ]],
    "supported-platforms": ["squares": "shared"],
]
let json = try JSONSerialization.data(withJSONObject: icon, options: [.prettyPrinted, .sortedKeys])
try json.write(to: bundle.appendingPathComponent("icon.json"))
print("Wrote \(bundle.path)")
