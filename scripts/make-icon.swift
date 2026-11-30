// Draws the 1024×1024 app icon. Run through scripts/make-icon.sh, which also builds AppIcon.icns.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("Could not create bitmap") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

// macOS icon grid: an 824pt rounded square centred on a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)

// Soft drop shadow under the tile.
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = color(0x000000, 0.35)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
color(0x2B3FE0).setFill()
tilePath.fill()
NSGraphicsContext.restoreGraphicsState()

// Background: bright sky blue at the top to deep indigo at the bottom.
NSGradient(colors: [color(0x5AC8FA), color(0x3A6FF7), color(0x2A2FB8)], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
    .draw(in: tilePath, angle: -90)

// Gentle glass highlight on the upper half.
NSGraphicsContext.saveGraphicsState()
tilePath.addClip()
let highlight = NSBezierPath(ovalIn: NSRect(x: -60, y: 560, width: 1144, height: 620))
NSGradient(colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)])!.draw(in: highlight, angle: -90)
NSGraphicsContext.restoreGraphicsState()

func drawSymbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight, colors: [NSColor], center: NSPoint, glow: NSColor? = nil) {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: colors))
    guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
        fatalError("Missing SF Symbol \(name)")
    }
    let rect = NSRect(
        x: center.x - image.size.width / 2,
        y: center.y - image.size.height / 2,
        width: image.size.width,
        height: image.size.height
    )
    NSGraphicsContext.saveGraphicsState()
    if let glow {
        let s = NSShadow()
        s.shadowColor = glow
        s.shadowBlurRadius = 30
        s.shadowOffset = .zero
        s.set()
    }
    image.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
}

// The drive, with a light shadow so it lifts off the background.
drawSymbol(
    "externaldrive.fill",
    pointSize: 360,
    weight: .regular,
    colors: [.white],
    center: NSPoint(x: 512, y: 440),
    glow: color(0x0B1460, 0.45)
)

// Sparkles: "clean".
drawSymbol(
    "sparkles",
    pointSize: 230,
    weight: .semibold,
    colors: [color(0xFFE066)],
    center: NSPoint(x: 680, y: 705),
    glow: color(0xFFB300, 0.55)
)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG encoding failed") }
try png.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
