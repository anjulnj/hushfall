// Art.swift: the small pictures that fall, drift or visit. All drawn in code, nothing downloaded.
// Used by: Themes.swift. Each picture is made once and shared, which keeps memory low.
import AppKit

enum Art {
    private static var cache: [String: CGImage] = [:]

    /// Returns the picture with this name (drawn on first use).
    static func image(_ name: String) -> CGImage {
        if let i = cache[name] { return i }
        let i = draw(name)
        cache[name] = i
        return i
    }

    static func forgetAll() { cache.removeAll() }

    private static func fill(_ p: NSBezierPath, _ c: NSColor) { c.setFill(); p.fill() }
    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
        fill(NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)), c)
    }
    private static func poly(_ pts: [(CGFloat, CGFloat)], _ c: NSColor) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: pts[0].0, y: pts[0].1))
        for q in pts.dropFirst() { p.line(to: NSPoint(x: q.0, y: q.1)) }
        p.close(); fill(p, c)
    }
    private static func line(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: NSColor, _ w: CGFloat) {
        let p = NSBezierPath(); p.move(to: NSPoint(x: a.0, y: a.1)); p.line(to: NSPoint(x: b.0, y: b.1))
        p.lineWidth = w; p.lineCapStyle = .round; c.setStroke(); p.stroke()
    }
    /// A soft round glow.
    private static func glow(_ box: CGFloat, _ c: NSColor, core: CGFloat) -> CGImage {
        makeImage(box, box) { _ in
            let g = NSGradient(colors: [c, c.withAlphaComponent(0.55), c.withAlphaComponent(0)],
                               atLocations: [0, core, 1], colorSpace: .sRGB)!
            g.draw(fromCenter: NSPoint(x: box / 2, y: box / 2), radius: 0,
                   toCenter: NSPoint(x: box / 2, y: box / 2), radius: box / 2, options: [])
        }
    }

    private static func draw(_ name: String) -> CGImage {
        switch name {
        case "flakeSoft": return glow(12, .white, core: 0.45)
        case "flakeStar":
            return makeImage(22, 22) { _ in
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3
                    let c = (CGFloat(11), CGFloat(11))
                    let tip = (11 + cos(a) * 9.5, 11 + sin(a) * 9.5)
                    line(c, tip, .white, 1.3)
                    let m = (11 + cos(a) * 5.5, 11 + sin(a) * 5.5)
                    for s in [CGFloat(-0.75), 0.75] {
                        line(m, (m.0 + cos(a + s) * 3.2, m.1 + sin(a + s) * 3.2), .white, 1)
                    }
                }
            }
        case "petalPink", "petalWhite":
            let c = name == "petalPink" ? NSColor(hex: 0xFFB3CC) : NSColor(hex: 0xFFE4EE)
            return makeImage(14, 12) { _ in
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 1, y: 6))
                p.curve(to: NSPoint(x: 13, y: 9), controlPoint1: NSPoint(x: 3, y: 13), controlPoint2: NSPoint(x: 10, y: 12))
                p.line(to: NSPoint(x: 11, y: 6)); p.line(to: NSPoint(x: 13, y: 3))
                p.curve(to: NSPoint(x: 1, y: 6), controlPoint1: NSPoint(x: 10, y: 0), controlPoint2: NSPoint(x: 3, y: -1))
                fill(p, c)
            }
        case "leafRed", "leafOrange", "leafGold":
            let c = NSColor(hex: name == "leafRed" ? 0xC8442C : name == "leafOrange" ? 0xE8802A : 0xF0B83A)
            return makeImage(20, 16) { _ in
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 2, y: 8))
                p.curve(to: NSPoint(x: 19, y: 8), controlPoint1: NSPoint(x: 6, y: 18), controlPoint2: NSPoint(x: 14, y: 14))
                p.curve(to: NSPoint(x: 2, y: 8), controlPoint1: NSPoint(x: 14, y: 2), controlPoint2: NSPoint(x: 6, y: -2))
                fill(p, c)
                line((1, 7), (15, 8), NSColor(hex: 0x6B2D12, alpha: 0.7), 0.8)
                for x in [CGFloat(6), 10] {
                    line((x, 7.4), (x + 3, 11), NSColor(hex: 0x6B2D12, alpha: 0.45), 0.6)
                    line((x, 7.4), (x + 3, 4.5), NSColor(hex: 0x6B2D12, alpha: 0.45), 0.6)
                }
            }
        case "rain":
            return makeImage(3, 22) { _ in
                NSGradient(starting: NSColor(hex: 0xBFE0FF, alpha: 0.95), ending: NSColor(hex: 0xBFE0FF, alpha: 0))!
                    .draw(in: NSBezierPath(roundedRect: NSRect(x: 0.6, y: 0, width: 1.6, height: 22), xRadius: 0.8, yRadius: 0.8), angle: 90)
            }
        case "drop": return glow(6, NSColor(hex: 0xCFE8FF), core: 0.5)
        case "firefly": return glow(22, NSColor(hex: 0xF6FF8A), core: 0.18)
        case "spark": return glow(8, NSColor(hex: 0xFFF3C4), core: 0.25)
        case "star":
            return makeImage(16, 16) { _ in
                poly([(8, 16), (9.6, 9.6), (16, 8), (9.6, 6.4), (8, 0), (6.4, 6.4), (0, 8), (6.4, 9.6)], NSColor(hex: 0xFFF1B0))
            }
        case "confettiPink", "confettiBlue", "confettiYellow", "confettiGreen", "confettiViolet":
            let colours: [String: UInt32] = ["confettiPink": 0xFF5C8A, "confettiBlue": 0x3FA9FF,
                                             "confettiYellow": 0xFFD23F, "confettiGreen": 0x34D399, "confettiViolet": 0xA78BFA]
            return makeImage(8, 12) { _ in
                fill(NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 6, height: 10), xRadius: 1.5, yRadius: 1.5), NSColor(hex: colours[name]!))
            }
        case "heartRed", "heartPink":
            let c = NSColor(hex: name == "heartRed" ? 0xFF3B5C : 0xFF8FB1)
            return makeImage(18, 16) { _ in
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 9, y: 1))
                p.curve(to: NSPoint(x: 9, y: 12), controlPoint1: NSPoint(x: -6, y: 10), controlPoint2: NSPoint(x: 4, y: 20))
                p.curve(to: NSPoint(x: 9, y: 1), controlPoint1: NSPoint(x: 14, y: 20), controlPoint2: NSPoint(x: 24, y: 10))
                fill(p, c)
                oval(4, 9, 3, 2.5, NSColor.white.withAlphaComponent(0.65))
            }
        case "bubble":
            return makeImage(30, 30) { _ in
                let r = NSRect(x: 1.5, y: 1.5, width: 27, height: 27)
                NSGradient(colors: [NSColor.white.withAlphaComponent(0.02), NSColor(hex: 0x9FE7FF, alpha: 0.35)])!
                    .draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero)
                let ring = NSBezierPath(ovalIn: r); ring.lineWidth = 1.2
                NSColor(hex: 0xD6F4FF, alpha: 0.85).setStroke(); ring.stroke()
                oval(8, 18, 6, 4.5, NSColor.white.withAlphaComponent(0.9))
                oval(20, 7, 2.5, 2.5, NSColor.white.withAlphaComponent(0.6))
            }
        case "bat":
            return makeImage(26, 14) { _ in
                let c = NSColor(hex: 0x1D1230)
                poly([(0, 9), (6, 13), (10, 9), (11.5, 12), (13, 10), (14.5, 12), (16, 9), (20, 13), (26, 9),
                      (21, 7), (20, 3), (17, 6), (14, 2), (13, 4), (12, 2), (9, 6), (6, 3), (5, 7)], c)
                oval(11.4, 8, 1.3, 1.3, NSColor(hex: 0xFFB02E)); oval(13.4, 8, 1.3, 1.3, NSColor(hex: 0xFFB02E))
            }
        case "ember": return glow(10, NSColor(hex: 0xFF8A1F), core: 0.3)
        case "octaBlue", "octaTeal", "octaViolet":     // little eight-sided crystals
            let base = NSColor(hex: name == "octaBlue" ? 0x5AB0FF : name == "octaTeal" ? 0x45DDC4 : 0xB79CFF)
            let hi = base.blended(withFraction: 0.55, of: .white)!, lo = base.blended(withFraction: 0.35, of: .black)!
            return makeImage(18, 20) { _ in
                poly([(9, 20), (1, 10), (8, 8)], hi); poly([(9, 20), (8, 8), (17, 10)], base)
                poly([(1, 10), (9, 0), (8, 8)], base); poly([(8, 8), (9, 0), (17, 10)], lo)
                line((9, 20), (8, 8), NSColor.white.withAlphaComponent(0.8), 0.6)
            }
        case "plow":                  // a little teal truck; the wheels are separate, so they can turn
            return makeImage(110, 66) { _ in
                let body = NSColor(hex: 0x1FA6A0), deep = NSColor(hex: 0x126E73), dark = NSColor(hex: 0x23303C)
                fill(NSBezierPath(roundedRect: NSRect(x: 2, y: 15, width: 82, height: 20), xRadius: 10, yRadius: 10), body)
                let cab = NSBezierPath()
                cab.move(to: NSPoint(x: 36, y: 32)); cab.line(to: NSPoint(x: 36, y: 50))
                cab.curve(to: NSPoint(x: 56, y: 60), controlPoint1: NSPoint(x: 36, y: 57), controlPoint2: NSPoint(x: 44, y: 60))
                cab.curve(to: NSPoint(x: 78, y: 32), controlPoint1: NSPoint(x: 70, y: 60), controlPoint2: NSPoint(x: 76, y: 46))
                cab.close(); fill(cab, body)
                oval(44, 36, 24, 20, NSColor(hex: 0xCDEFFF)); oval(50, 37, 10, 10, NSColor(hex: 0xF3F7FF)); oval(52, 42, 2, 2, dark); oval(56, 42, 2, 2, dark)
                fill(NSBezierPath(roundedRect: NSRect(x: 4, y: 17, width: 78, height: 5), xRadius: 2.5, yRadius: 2.5), deep)
                oval(6, 25, 7, 7, NSColor(hex: 0xFFE27A))
                oval(51, 58, 9, 7, NSColor(hex: 0xFF5C8A))
                let blade = NSBezierPath()
                blade.move(to: NSPoint(x: 90, y: 34)); blade.curve(to: NSPoint(x: 106, y: 3), controlPoint1: NSPoint(x: 90, y: 16), controlPoint2: NSPoint(x: 96, y: 6))
                blade.line(to: NSPoint(x: 94, y: 3)); blade.curve(to: NSPoint(x: 84, y: 30), controlPoint1: NSPoint(x: 88, y: 10), controlPoint2: NSPoint(x: 84, y: 18))
                blade.close(); fill(blade, NSColor(hex: 0xE7ECF5))
                line((82, 22), (90, 20), dark, 3.5)
            }
        case "wheel":
            return makeImage(14, 14) { _ in
                oval(0, 0, 14, 14, NSColor(hex: 0xAEB6C4)); oval(5, 5, 4, 4, NSColor(hex: 0x2B2F3A))
                for k in 0..<3 {
                    let a = CGFloat(k) * .pi / 3
                    line((7 - cos(a) * 5, 7 - sin(a) * 5), (7 + cos(a) * 5, 7 + sin(a) * 5), NSColor(hex: 0x5B6275), 1)
                }
            }
        case "lump", "grain":
            let small = name == "grain"
            return makeImage(18, small ? 12 : 18) { _ in
                if small {                       // a soft dent with a lit edge, scattered on snow caps
                    oval(3, 2, 11, 6, NSColor(hex: 0x7E98D2, alpha: 0.26)); oval(2, 4.5, 10, 5, NSColor(white: 1, alpha: 0.85))
                    oval(14, 8, 1.6, 1.6, .white)
                } else {
                    FriendArt.ball(1.5, 1.5, 15, 15, NSColor(hex: 0xEDF3FF), .snow)
                }
            }
        case "santa":
            return makeImage(96, 84) { _ in
                let red = NSColor(hex: 0xD0202F), dark = NSColor(hex: 0x8E1220), gold = NSColor(hex: 0xF2C14E)
                FriendArt.ball(8, 30, 34, 34, NSColor(hex: 0x8C5A34), .smooth)                       // the sack
                oval(18, 58, 14, 9, NSColor(hex: 0x6E4325))
                FriendArt.ball(40, 28, 32, 36, red, .smooth)                                         // coat
                oval(47, 50, 22, 20, NSColor(hex: 0xF4C4A0)); oval(46, 40, 24, 19, .white)            // face, beard
                oval(53, 60, 3, 3.4, NSColor(hex: 0x1E2136)); oval(62, 60, 3, 3.4, NSColor(hex: 0x1E2136)); oval(57, 54, 6, 5, NSColor(hex: 0xE8806E))
                poly([(45, 66), (70, 66), (52, 82), (39, 74)], red); fill(NSBezierPath(roundedRect: NSRect(x: 44, y: 63, width: 28, height: 6), xRadius: 3, yRadius: 3), .white)
                oval(35, 70, 9, 9, .white); line((66, 42), (82, 52), red, 8); oval(78, 48, 9, 9, NSColor(hex: 0x1F7A4A))
                let body = NSBezierPath()
                body.move(to: NSPoint(x: 6, y: 44))
                body.curve(to: NSPoint(x: 28, y: 16), controlPoint1: NSPoint(x: 4, y: 26), controlPoint2: NSPoint(x: 12, y: 16))
                body.line(to: NSPoint(x: 70, y: 16))
                body.curve(to: NSPoint(x: 90, y: 46), controlPoint1: NSPoint(x: 86, y: 18), controlPoint2: NSPoint(x: 90, y: 30))
                body.curve(to: NSPoint(x: 6, y: 44), controlPoint1: NSPoint(x: 66, y: 30), controlPoint2: NSPoint(x: 30, y: 32))
                NSGradient(starting: dark, ending: red)!.draw(in: body, angle: 90); body.lineWidth = 2; gold.setStroke(); body.stroke()
                line((26, 16), (24, 7), gold, 3); line((66, 16), (68, 7), gold, 3)
                let runner = NSBezierPath(); runner.move(to: NSPoint(x: 6, y: 6)); runner.line(to: NSPoint(x: 74, y: 6))
                runner.curve(to: NSPoint(x: 90, y: 20), controlPoint1: NSPoint(x: 90, y: 6), controlPoint2: NSPoint(x: 94, y: 16))
                runner.lineWidth = 3; runner.lineCapStyle = .round; gold.setStroke(); runner.stroke()
            }
        case "deer":                             // without legs: they move separately
            return makeImage(66, 58) { _ in
                let coat = NSColor(hex: 0x9A6238), antler = NSColor(hex: 0xE3C99A)
                for (x, y) in [(CGFloat(46), CGFloat(40)), (55, 40)] {
                    line((x, y), (x - 2, y + 15), antler, 2); line((x - 1, y + 7), (x - 7, y + 12), antler, 1.6); line((x - 1.6, y + 11), (x + 5, y + 16), antler, 1.6)
                }
                poly([(36, 20), (48, 36), (58, 30), (46, 12)], coat)
                FriendArt.ball(6, 6, 42, 24, coat, .fur); FriendArt.ball(42, 24, 20, 18, coat, .fur)
                oval(55, 25, 10, 9, NSColor(hex: 0xD8B286)); oval(61, 29, 5, 4.5, NSColor(hex: 0xC8303C)); oval(52, 33, 3, 3.4, NSColor(hex: 0x1E2136))
                oval(2, 19, 9, 8, NSColor(hex: 0xF6EEE0)); oval(14, 7, 26, 9, NSColor(hex: 0xD8B286, alpha: 0.9))
                line((40, 21), (47, 28), NSColor(hex: 0xC8303C), 3); oval(43, 17, 5, 5, NSColor(hex: 0xF2C14E))
            }
        case "deerLeg":
            return makeImage(8, 24) { _ in
                line((4, 22), (4, 5), NSColor(hex: 0x7A4B2A), 4.6); line((4, 5), (4.6, 2.5), NSColor(hex: 0x241A14), 4.8)
            }
        case "puff": return glow(14, NSColor(white: 0.85, alpha: 0.8), core: 0.4)
        case "note":
            return makeImage(14, 18) { _ in
                oval(1, 1, 7, 5.5, NSColor(hex: 0xFFE27A)); line((7.5, 4), (7.5, 16), NSColor(hex: 0xFFE27A), 1.6)
                line((7.5, 16), (12.5, 12), NSColor(hex: 0xFFE27A), 2)
            }
        default: return glow(8, .white, core: 0.4)
        }
    }
}
