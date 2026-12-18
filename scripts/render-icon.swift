// Renders Mirage's app icon into app/Mirage/Mirage/AppIcon.icon (Icon Composer bundle).
// Usage: swift scripts/render-icon.swift [output .icon path]
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Appearance {
    let name: String
    let background: (top: String, bottom: String)
    /// Violet, pink and blue light pooling over the background, like the app's glow.
    let glow: (primary: String, secondary: String, tertiary: String)
    let glyph: String
}

let light = Appearance(name: "light", background: ("#5B4BE8", "#3A2BB0"),
                       glow: ("#8F7CFF", "#FF7DB0", "#5CC8FF"), glyph: "#FFFFFF")
let dark = Appearance(name: "dark", background: ("#1C1650", "#0E0B2A"),
                      glow: ("#4A3BD0", "#8A2C7E", "#16658A"), glyph: "#D9D4FF")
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

/// The Mac's screen: a solid pane that Liquid Glass turns into frosted glass.
func screen() -> CGPath {
    CGPath(roundedRect: CGRect(x: 216, y: 188, width: 592, height: 392), cornerWidth: 64, cornerHeight: 64, transform: nil)
}

/// Shimmering lines under the screen, like heat haze: the screen seen somewhere else.
/// `weight` thickens the lines for the menu bar, where the icon's hairlines would vanish.
func haze(weight: CGFloat = 1) -> CGPath {
    let glyph = CGMutablePath()
    let lines: [(y: CGFloat, inset: CGFloat, width: CGFloat)] = [(672, 232, 44), (748, 302, 36), (816, 372, 28)]
    for line in lines {
        let wave = shimmer(y: line.y, from: line.inset, to: 1024 - line.inset, amplitude: 34)
        glyph.addPath(wave.copy(strokingWithWidth: line.width * weight, lineCap: .round, lineJoin: .round, miterLimit: 10))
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

func canvas() -> CGContext {
    CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func write(_ ctx: CGContext, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

/// Icon Composer's canvas is the icon body, so the 824 grid body is scaled up to fill 1024.
func writeShape(_ path: CGPath, color hex: String, alpha: CGFloat, to url: URL) throws {
    let ctx = canvas()
    let scale: CGFloat = 1024 / 824
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: scale, y: -scale)
    ctx.translateBy(x: -512, y: -512)
    ctx.addPath(path)
    ctx.setFillColor(color(hex).copy(alpha: alpha)!)
    ctx.fillPath()
    try write(ctx, to: url)
}

/// Three soft pools of light, placed like the app's glow backdrop.
func writeGlow(_ appearance: Appearance, to url: URL) throws {
    let ctx = canvas()
    let pools: [(hex: String, center: CGPoint, radius: CGFloat)] = [
        (appearance.glow.primary, point(180, 860), 760),
        (appearance.glow.tertiary, point(900, 900), 560),
        (appearance.glow.secondary, point(860, 120), 720),
    ]
    for pool in pools {
        let c = color(pool.hex)
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [c, c.copy(alpha: 0)!] as CFArray,
                                  locations: [0, 1])!
        ctx.drawRadialGradient(gradient, startCenter: pool.center, startRadius: 0, endCenter: pool.center, endRadius: pool.radius,
                               options: [])
    }
    try write(ctx, to: url)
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

for old in (try? FileManager.default.contentsOfDirectory(atPath: assets.path)) ?? [] {
    try FileManager.default.removeItem(at: assets.appendingPathComponent(old))
}
for appearance in [light, dark] {
    try writeGlow(appearance, to: assets.appendingPathComponent("glow-\(appearance.name).png"))
    try writeShape(screen(), color: appearance.glyph, alpha: 1, to: assets.appendingPathComponent("screen-\(appearance.name).png"))
    try writeShape(haze(), color: appearance.glyph, alpha: 1, to: assets.appendingPathComponent("haze-\(appearance.name).png"))
}

// MARK: - Menu bar

/// The app icon's glyph as a vector template for the menu bar: an outlined screen while waiting, filled once a device is connected.
func writeMenuBarGlyph(filled: Bool, named name: String) throws {
    let set = root.appendingPathComponent("app/Mirage/Mirage/Assets.xcassets/\(name).imageset")
    try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
    let crop = CGRect(x: 180, y: 150, width: 664, height: 726)
    var box = CGRect(x: 0, y: 0, width: 18 * crop.width / crop.height, height: 18)
    let url = set.appendingPathComponent("\(name).pdf")
    guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
    ctx.beginPDFPage(nil)
    ctx.scaleBy(x: box.height / crop.height, y: -box.height / crop.height)
    ctx.translateBy(x: -crop.minX, y: -crop.maxY)
    let glyph = CGMutablePath()
    glyph.addPath(filled ? screen() : screen().copy(strokingWithWidth: 56, lineCap: .round, lineJoin: .round, miterLimit: 10))
    glyph.addPath(haze(weight: 1.1))
    ctx.addPath(glyph)
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.endPDFPage()
    ctx.closePDF()
    let contents: [String: Any] = [
        "images": [["filename": "\(name).pdf", "idiom": "universal"]],
        "info": ["author": "xcode", "version": 1],
        "properties": ["preserves-vector-representation": true, "template-rendering-intent": "template"],
    ]
    try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
        .write(to: set.appendingPathComponent("Contents.json"))
}

try writeMenuBarGlyph(filled: false, named: "MenuBarWaiting")
try writeMenuBarGlyph(filled: true, named: "MenuBarConnected")

func layer(_ name: String, glass: Bool, opacity: Double = 1) -> [String: Any] {
    ["name": name, "glass": glass, "opacity": opacity,
     "image-name-specializations": [["value": "\(name)-light.png"], ["appearance": "dark", "value": "\(name)-dark.png"]]]
}

let icon: [String: Any] = [
    "fill-specializations": [["value": fill(light)], ["appearance": "dark", "value": fill(dark)]],
    // Front group first: the glass screen floats over the haze, which sits on the glow.
    "groups": [
        [
            "layers": [layer("screen", glass: true, opacity: 0.6)],
            "shadow": ["kind": "layer-color", "opacity": 0.5],
            "specular": true,
            "translucency": ["enabled": true, "value": 0.6],
        ],
        [
            "layers": [layer("haze", glass: true)],
            "shadow": ["kind": "neutral", "opacity": 0.35],
            "specular": true,
            "translucency": ["enabled": false, "value": 0.5],
        ],
        [
            "layers": [layer("glow", glass: false)],
            "shadow": ["kind": "none", "opacity": 0],
            "specular": false,
            "translucency": ["enabled": false, "value": 0.5],
        ],
    ],
    "supported-platforms": ["squares": "shared"],
]
let json = try JSONSerialization.data(withJSONObject: icon, options: [.prettyPrinted, .sortedKeys])
try json.write(to: bundle.appendingPathComponent("icon.json"))
print("Wrote \(bundle.path)")
