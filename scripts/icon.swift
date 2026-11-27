// icon.swift: draws the app icon (a glass squircle with a snow globe night) into Icon.icns.
// scripts/build.sh runs it.
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let k = CGFloat(px) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: k, y: k)
    func c(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
    }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.35); sh.shadowBlurRadius = 28; sh.shadowOffset = NSSize(width: 0, height: -14)
    sh.set(); c(0x1B2A5A).setFill(); tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    tile.addClip()
    NSGradient(colors: [c(0x7FA6FF), c(0x2D3F8F), c(0x0E1338)], atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
        .draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 90)
    // snow ground
    c(0xBFD2F5).setFill(); NSBezierPath(ovalIn: NSRect(x: -60, y: -150, width: 760, height: 470)).fill()
    c(0xEEF4FF).setFill(); NSBezierPath(ovalIn: NSRect(x: 260, y: -190, width: 900, height: 480)).fill()
    func ball(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat) {
        NSGradient(colors: [c(0xFFFFFF), c(0xEAF1FF), c(0xA9BCE6)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
            .draw(in: NSBezierPath(ovalIn: NSRect(x: x - d / 2, y: y, width: d, height: d)), relativeCenterPosition: NSPoint(x: -0.35, y: 0.4))
    }
    ball(512, 190, 340); ball(512, 460, 250)
    c(0x171A33).setFill()
    for x in [CGFloat(465), 555] { NSBezierPath(ovalIn: NSRect(x: x - 18, y: 605, width: 36, height: 36)).fill() }
    let nose = NSBezierPath(); nose.move(to: NSPoint(x: 505, y: 590)); nose.line(to: NSPoint(x: 645, y: 560)); nose.line(to: NSPoint(x: 505, y: 545)); nose.close()
    c(0xFF8A1F).setFill(); nose.fill()
    let scarf = NSBezierPath(); scarf.lineWidth = 62; scarf.lineCapStyle = .round
    scarf.move(to: NSPoint(x: 405, y: 505)); scarf.curve(to: NSPoint(x: 620, y: 505), controlPoint1: NSPoint(x: 460, y: 450), controlPoint2: NSPoint(x: 565, y: 450))
    scarf.move(to: NSPoint(x: 590, y: 480)); scarf.line(to: NSPoint(x: 630, y: 370))
    c(0xE23B4A).setStroke(); scarf.stroke()
    let hat = NSBezierPath(); hat.move(to: NSPoint(x: 400, y: 665))
    hat.curve(to: NSPoint(x: 700, y: 735), controlPoint1: NSPoint(x: 440, y: 870), controlPoint2: NSPoint(x: 640, y: 850))
    hat.curve(to: NSPoint(x: 625, y: 665), controlPoint1: NSPoint(x: 645, y: 740), controlPoint2: NSPoint(x: 630, y: 710)); hat.close()
    c(0xD7263D).setFill(); hat.fill()
    c(0xFFFFFF).setFill()
    NSBezierPath(roundedRect: NSRect(x: 382, y: 640, width: 262, height: 58), xRadius: 29, yRadius: 29).fill()
    NSBezierPath(ovalIn: NSRect(x: 662, y: 695, width: 78, height: 78)).fill()
    for (x, y, d, a) in [(220.0, 760.0, 34.0, 0.95), (300, 560, 22, 0.8), (190, 430, 16, 0.7), (780, 820, 26, 0.9),
                         (820, 520, 34, 0.85), (730, 360, 18, 0.7), (360, 840, 16, 0.7), (850, 680, 14, 0.6)] {
        c(0xFFFFFF, CGFloat(a)).setFill(); NSBezierPath(ovalIn: NSRect(x: x, y: y, width: d, height: d)).fill()
    }
    // glass highlight
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.28), NSColor.white.withAlphaComponent(0)])!
        .draw(in: NSBezierPath(ovalIn: NSRect(x: -40, y: 640, width: 1100, height: 520)), angle: -90)
    let rim = NSBezierPath(roundedRect: NSRect(x: 103, y: 103, width: 818, height: 818), xRadius: 187, yRadius: 187)
    rim.lineWidth = 6; NSColor.white.withAlphaComponent(0.22).setStroke(); rim.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// Writes the .icns file directly (a short header, then one PNG per size), so no extra tool is needed.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
func be(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).bigEndian) { Data($0) } }
var chunks = Data()
for (type, px) in [("icp4", 16), ("ic11", 32), ("icp5", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256),
                   ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)] {
    let png = draw(px)
    chunks += Data(type.utf8) + be(png.count + 8) + png
}
try! (Data("icns".utf8) + be(chunks.count + 8) + chunks).write(to: out)
try! draw(1024).write(to: out.deletingLastPathComponent().appendingPathComponent("icon_preview.png"))
