// FriendArt.swift: draws the little characters and what they wear.
// Used by: Friends.swift (the windows) and Wardrobe.swift (the buttons).
// To add a hat: add its id and name to `hats`, then a `case` in `drawHat`.
import AppKit

struct FriendSpec: Equatable {
    var kind: String
    var hat = "none"
    var face = "none"
    var neck = "none"
    var tint = 0
    var clothes = "none"
    var held = "none"
    var decor: [String] = []        // only the little tree uses these
}

enum FriendArt {
    static let canvas = CGSize(width: 120, height: 170)

    static let kinds: [(id: String, name: String)] = [
        ("snowman", "Snowman"), ("penguin", "Penguin"), ("cat", "Cat"), ("bunny", "Bunny"), ("bear", "Bear"),
        ("frog", "Frog"), ("duck", "Duckling"), ("ghost", "Ghost"), ("pumpkin", "Pumpkin"),
        ("mushroom", "Mushroom"), ("robot", "Robot"), ("tree", "Little tree"), ("yeti", "Yeti")]

    static let outfits: [(id: String, name: String)] = [
        ("none", "No clothes"), ("sweater", "Jumper"), ("vest", "Waistcoat"), ("dress", "Dress"),
        ("tutu", "Tutu"), ("suit", "Suit"), ("hoodie", "Hoodie"), ("raincoat", "Raincoat"),
        ("overalls", "Dungarees"), ("poncho", "Poncho"), ("sash", "Sash"), ("armour", "Armour")]

    static let helds: [(id: String, name: String)] = [
        ("none", "Nothing"), ("balloon", "Balloon"), ("candycane", "Candy cane"), ("mug", "Cocoa"),
        ("flask", "Lab flask"), ("book", "Book"), ("lantern", "Lantern"), ("flag", "Flag"),
        ("present", "Present"), ("wand", "Wand"), ("flower", "Flower"), ("broom", "Broom")]

    static let decorations: [(id: String, name: String)] = [
        ("star", "Star"), ("baubles", "Baubles"), ("lights", "Lights"), ("candycanes", "Candy canes"),
        ("tinsel", "Tinsel"), ("snowcaps", "Snow"), ("bows", "Bows"), ("presents", "Presents")]

    static let hats: [(id: String, name: String)] = [
        ("none", "No hat"), ("tophat", "Top hat"), ("bobble", "Bobble hat"), ("crown", "Crown"),
        ("cowboy", "Cowboy"), ("party", "Party hat"), ("earmuffs", "Earmuffs"), ("viking", "Viking"),
        ("santa", "Santa"), ("elf", "Elf"), ("antlers", "Antlers"), ("headphones", "Headphones"),
        ("pirate", "Pirate"), ("grad", "Graduate"), ("witch", "Witch"), ("flower", "Flower")]

    static let faces: [(id: String, name: String)] = [
        ("none", "Plain"), ("glasses", "Glasses"), ("shades", "Sunglasses"), ("goggles", "Lab goggles"),
        ("monocle", "Monocle"), ("mustache", "Moustache"), ("blush", "Blush"), ("clown", "Red nose"),
        ("hearts", "Heart eyes"), ("beard", "Beard"), ("sleepy", "Sleepy"), ("wink", "Wink")]

    static let necks: [(id: String, name: String)] = [
        ("none", "Nothing"), ("redscarf", "Red scarf"), ("stripes", "Stripy scarf"), ("bowtie", "Bow tie"),
        ("tie", "Tie"), ("lights", "Fairy lights"), ("medal", "Medal"), ("bell", "Bell"), ("cape", "Cape"),
        ("labcoat", "Lab coat"), ("pearls", "Pearls"), ("badge", "Heart badge")]

    static let tints: [(name: String, colour: UInt32?)] = [
        ("Natural", nil), ("Rose", 0xFF9EC2), ("Sky", 0x8FD0FF), ("Mint", 0x93E6BC), ("Lemon", 0xFFE27A),
        ("Lilac", 0xC3AEFF), ("Peach", 0xFFB38A), ("Night", 0x4A4F7A)]

    /// The pieces of a friend. They are drawn separately so that each can move on its own.
    struct Parts: OptionSet {
        let rawValue: Int
        static let shadow = Parts(rawValue: 1), base = Parts(rawValue: 2), arm = Parts(rawValue: 4), eyes = Parts(rawValue: 8)
        static let mouth = Parts(rawValue: 16), face = Parts(rawValue: 32), hat = Parts(rawValue: 64)
        static let happyEyes = Parts(rawValue: 128), laugh = Parts(rawValue: 256)
        static let whole: Parts = [.shadow, .base, .arm, .eyes, .mouth, .face, .hat]
    }

    /// Where the head, eyes and neck are, so any hat fits any friend.
    struct Anchors {
        var headX: CGFloat = 60
        var headY: CGFloat          // centre of the head
        var r: CGFloat              // half width of the head
        var top: CGFloat            // where a hat sits
        var eyeY: CGFloat
        var eyeGap: CGFloat
        var neckY: CGFloat
        var neckW: CGFloat
    }

    /// Where the waving arm turns.
    static func shoulder(_ kind: String) -> CGPoint {
        let a = anchors(kind)
        switch kind {
        case "snowman": return CGPoint(x: 80, y: 62)
        case "robot": return CGPoint(x: 86, y: 46)
        default: return CGPoint(x: 60 + a.neckW / 2 - 4, y: max(16, a.neckY - 10))
        }
    }

    /// Snowman and robot always show their arm, behind the body. The others reach out only to wave.
    static func hasOwnArm(_ kind: String) -> Bool { kind == "snowman" || kind == "robot" }

    private static func mouthPoint(_ kind: String) -> CGPoint {
        let y: [String: CGFloat] = ["snowman": 88, "penguin": 62, "cat": 61, "bunny": 55, "bear": 61, "frog": 37,
                                    "duck": 54, "ghost": 65, "pumpkin": 31, "mushroom": 22, "robot": 73, "tree": 47, "yeti": 70]
        return CGPoint(x: 60, y: y[kind] ?? 40)
    }

    private static let natural: [String: UInt32] = [
        "snowman": 0xEEF4FF, "penguin": 0x2F3A5C, "cat": 0xF2A65A, "bunny": 0xF1ECF4, "bear": 0xB7794A, "frog": 0x6FCF52,
        "duck": 0xFFD93D, "ghost": 0xF2EEFF, "pumpkin": 0xF28C28, "mushroom": 0xE5484D, "robot": 0xAEB9CC, "tree": 0x2E8B57, "yeti": 0xF3EFE6]

    private static func colour(_ s: FriendSpec) -> NSColor {
        c(tints[min(max(0, s.tint), tints.count - 1)].colour ?? natural[s.kind] ?? 0xEEF4FF)
    }

    private static func drawArm(_ s: FriendSpec) {
        let sh = shoulder(s.kind), col = colour(s)
        switch s.kind {
        case "snowman":
            line(sh.x, sh.y, 106, 76, c(0x7A5232), 2.8)
            line(93, 69, 95, 80, c(0x7A5232), 1.8); line(101, 73, 111, 73, c(0x7A5232), 1.6)
        case "robot":
            let dark = col.blended(withFraction: 0.45, of: c(0x1B2340))!
            line(sh.x, sh.y, 101, 29, dark, 6); dot(101, 28, 6.5, col)
        default:
            let skin = s.kind == "mushroom" ? c(0xFFF0DA) : col
            let edge = skin.blended(withFraction: 0.3, of: c(0x1B2340))!
            line(sh.x, sh.y, sh.x + 20, sh.y + 8, edge, 11.5); dot(sh.x + 21, sh.y + 9, 8.2, edge)
            line(sh.x, sh.y, sh.x + 20, sh.y + 8, skin, 9.5); dot(sh.x + 21, sh.y + 9, 7.2, skin)
        }
    }

    private static func drawHappyEyes(_ s: FriendSpec) {
        guard s.face != "hearts" else { return }
        let a = anchors(s.kind), ink = s.kind == "robot" ? c(0x5CF2E0) : c(0x1E2136)
        for x in [60 - a.eyeGap, 60 + a.eyeGap] { curve((x - 4.5, a.eyeY - 2), (x, a.eyeY + 5.5), (x + 4.5, a.eyeY - 2), ink, 2.2) }
    }

    private static func drawLaugh(_ s: FriendSpec) {
        let m = mouthPoint(s.kind)
        let p = NSBezierPath()
        p.move(to: NSPoint(x: m.x - 8, y: m.y + 2))
        p.curve(to: NSPoint(x: m.x + 8, y: m.y + 2), controlPoint1: NSPoint(x: m.x - 7, y: m.y - 13), controlPoint2: NSPoint(x: m.x + 7, y: m.y - 13))
        p.close()
        (s.kind == "robot" ? c(0x5CF2E0) : c(0x4A1630)).setFill(); p.fill()
        if s.kind != "robot" { oval(m.x - 4, m.y - 7, 8, 4.5, c(0xFF7A93)) }
    }

    static func anchors(_ kind: String) -> Anchors {
        switch kind {
        case "snowman":  return Anchors(headY: 100, r: 22, top: 118, eyeY: 105, eyeGap: 8, neckY: 80, neckW: 36)
        case "penguin":  return Anchors(headY: 82, r: 28, top: 106, eyeY: 86, eyeGap: 10, neckY: 62, neckW: 52)
        case "cat", "bunny", "bear": return Anchors(headY: 76, r: 30, top: 101, eyeY: 80, eyeGap: 11, neckY: 49, neckW: 40)
        case "frog":     return Anchors(headY: 46, r: 34, top: 82, eyeY: 68, eyeGap: 18, neckY: 28, neckW: 60)
        case "duck":     return Anchors(headY: 70, r: 25, top: 92, eyeY: 75, eyeGap: 9, neckY: 48, neckW: 34)
        case "ghost":    return Anchors(headY: 78, r: 32, top: 104, eyeY: 80, eyeGap: 11, neckY: 50, neckW: 56)
        case "pumpkin":  return Anchors(headY: 46, r: 38, top: 80, eyeY: 54, eyeGap: 14, neckY: 22, neckW: 56)
        case "mushroom": return Anchors(headY: 46, r: 26, top: 92, eyeY: 36, eyeGap: 9, neckY: 20, neckW: 36)
        case "robot":    return Anchors(headY: 82, r: 27, top: 104, eyeY: 85, eyeGap: 11, neckY: 56, neckW: 36)
        case "tree":     return Anchors(headY: 70, r: 24, top: 118, eyeY: 62, eyeGap: 9, neckY: 42, neckW: 52)
        case "yeti":     return Anchors(headY: 80, r: 28, top: 106, eyeY: 83, eyeGap: 9, neckY: 56, neckW: 46)
        case "gift":     return Anchors(headY: 30, r: 28, top: 60, eyeY: 30, eyeGap: 10, neckY: 20, neckW: 40)
        default: return Anchors(headY: 40, r: 30, top: 70, eyeY: 44, eyeGap: 10, neckY: 20, neckW: 40)
        }
    }

    // MARK: Drawing helpers

    private static func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor { NSColor(hex: hex, alpha: a) }
    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ col: NSColor) {
        col.setFill(); NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)).fill()
    }
    private static func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: NSColor) { oval(x - r, y - r, r * 2, r * 2, col) }
    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ col: NSColor) {
        col.setFill(); NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius).fill()
    }
    private static func shape(_ col: NSColor, _ build: (NSBezierPath) -> Void) {
        let p = NSBezierPath(); build(p); p.close(); col.setFill(); p.fill()
    }
    private static func poly(_ pts: [(CGFloat, CGFloat)], _ col: NSColor) {
        shape(col) { p in
            p.move(to: NSPoint(x: pts[0].0, y: pts[0].1))
            pts.dropFirst().forEach { p.line(to: NSPoint(x: $0.0, y: $0.1)) }
        }
    }
    private static func stroke(_ col: NSColor, _ w: CGFloat, _ build: (NSBezierPath) -> Void) {
        let p = NSBezierPath(); p.lineWidth = w; p.lineCapStyle = .round; p.lineJoinStyle = .round
        build(p); col.setStroke(); p.stroke()
    }
    private static func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ col: NSColor, _ w: CGFloat) {
        stroke(col, w) { $0.move(to: NSPoint(x: x0, y: y0)); $0.line(to: NSPoint(x: x1, y: y1)) }
    }
    private static func curve(_ a: (CGFloat, CGFloat), _ ctrl: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ col: NSColor, _ w: CGFloat) {
        stroke(col, w) {
            $0.move(to: NSPoint(x: a.0, y: a.1))
            $0.curve(to: NSPoint(x: b.0, y: b.1), controlPoint1: NSPoint(x: ctrl.0, y: ctrl.1), controlPoint2: NSPoint(x: ctrl.0, y: ctrl.1))
        }
    }
    /// What the surface of a round part is made of.
    enum Grain { case snow, fur, smooth }
    private static var grain = Grain.smooth

    /// A round, shaded body part: light from the upper left, a little light thrown back from below,
    /// a darker rim, and the grain of its material.
    static func ball(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ col: NSColor, _ made: Grain? = nil) {
        let kind = made ?? grain
        let r = NSRect(x: x, y: y, width: w, height: h)
        let p = NSBezierPath(ovalIn: r)
        let light = col.blended(withFraction: 0.6, of: .white) ?? col
        let mid = col.blended(withFraction: 0.1, of: .white) ?? col
        let dark = col.blended(withFraction: 0.26, of: c(0x2C3A6E)) ?? col
        let deep = col.blended(withFraction: 0.46, of: c(0x1C2450)) ?? col
        NSGradient(colors: [light, mid, col, dark, deep], atLocations: [0, 0.3, 0.55, 0.82, 1], colorSpace: .sRGB)!
            .draw(in: p, relativeCenterPosition: NSPoint(x: -0.38, y: 0.42))
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        p.addClip()
        var rng = SeededRandom(seed: UInt64(abs(x * 71 + y * 131 + w * 17 + h * 5)) &+ 11)
        switch kind {
        case .snow:                       // packed snow: little dents, each with a lit edge
            for _ in 0..<Int(w * h / 75) {
                let s = 1 + rng.unit() * rng.unit() * 6
                let bx = x + rng.unit() * w, by = y + rng.unit() * h
                oval(bx, by - s * 0.28, s, s * 0.75, c(0x6E86C4, 0.10 + rng.unit() * 0.13))
                oval(bx - s * 0.12, by + s * 0.12, s * 0.82, s * 0.56, c(0xFFFFFF, 0.28 + rng.unit() * 0.4))
            }
            for _ in 0..<Int(w / 5) { dot(x + rng.unit() * w * 0.75, y + h * 0.25 + rng.unit() * h * 0.7, 0.5 + rng.unit() * 0.5, .white) }
        case .fur:                        // many short hairs, lying outwards from the middle
            let hi = col.blended(withFraction: 0.5, of: .white)!, lo = col.blended(withFraction: 0.35, of: c(0x2A1E3C))!
            for _ in 0..<Int(w * h / 13) {
                let bx = x + rng.unit() * w, by = y + rng.unit() * h
                let an = atan2(by - r.midY, bx - r.midX) - 0.25 + (rng.unit() - 0.5) * 0.7
                let len = 2.2 + rng.unit() * 3.2
                line(bx, by, bx + cos(an) * len, by + sin(an) * len,
                     (rng.unit() < 0.5 ? hi : lo).withAlphaComponent(0.2 + rng.unit() * 0.25), 0.65)
            }
        case .smooth: break
        }
        NSGradient(colors: [c(0xDCE8FF, 0.34), c(0xDCE8FF, 0)])!
            .draw(from: NSPoint(x: r.midX + w * 0.1, y: y), to: NSPoint(x: r.midX, y: y + h * 0.3), options: [])
        let shine = NSRect(x: x + w * 0.16, y: y + h * 0.58, width: w * 0.34, height: h * 0.28)
        NSGradient(colors: [c(0xFFFFFF, kind == .fur ? 0.2 : 0.55), c(0xFFFFFF, 0)])!
            .draw(in: NSBezierPath(ovalIn: shine), relativeCenterPosition: .zero)
        let rim = NSBezierPath(ovalIn: r); rim.lineWidth = 3.2
        deep.withAlphaComponent(0.2).setStroke(); rim.stroke()
        ctx.restoreGState()
        p.lineWidth = 0.7; deep.withAlphaComponent(0.45).setStroke(); p.stroke()
    }

    /// A soft shadow where one part rests on another.
    private static func contact(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        NSGradient(colors: [c(0x2C3A6E, 0.38), c(0x2C3A6E, 0)])!
            .draw(in: NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)), relativeCenterPosition: .zero)
    }

    // MARK: Rendering

    /// A picture of the friend. `scale` is pixels per point (2 on a Retina screen).
    static func render(_ spec: FriendSpec, scale: CGFloat = 2) -> CGImage {
        makeImage(canvas.width, canvas.height, scale: scale) { _ in draw(spec, .whole) }
    }

    /// One moving piece, cut down to the area it covers (this saves a lot of memory). nil if it is empty.
    static func piece(_ spec: FriendSpec, _ parts: Parts, scale: CGFloat = 2) -> (image: CGImage, rect: CGRect)? {
        trimmed(makeImage(canvas.width, canvas.height, scale: scale) { _ in draw(spec, parts) }, scale: scale)
    }

    static func trimmed(_ img: CGImage, scale: CGFloat = 2) -> (image: CGImage, rect: CGRect)? {
        guard let data = img.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return nil }
        var x0 = img.width, y0 = img.height, x1 = -1, y1 = -1
        for y in 0..<img.height {
            let row = y * img.bytesPerRow
            for x in 0..<img.width where p[row + x * 4 + 3] > 2 {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = y
            }
        }
        guard x1 >= 0, let cut = img.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)) else { return nil }
        // picture rows count from the top, layers count from the bottom
        let rect = CGRect(x: CGFloat(x0) / scale, y: CGFloat(img.height - y1 - 1) / scale,
                          width: CGFloat(cut.width) / scale, height: CGFloat(cut.height) / scale)
        // copy, so the full-size picture can be released
        let own = makeImage(rect.width, rect.height, scale: scale) { $0.draw(cut, in: CGRect(origin: .zero, size: rect.size)) }
        return (own, rect)
    }

    /// A snowball (or leaf ball ...) or two stacked, in the pile's colours.
    static func renderBalls(count: Int, size: CGFloat, top: UInt32, shade: UInt32) -> CGImage {
        makeImage(canvas.width, canvas.height) { _ in
            let body = c(top).blended(withFraction: 0.12, of: c(shade))!
            ball(60 - size / 2, 3, size, size, body, .snow)
            if count > 1 {
                contact(60 - size * 0.34, 3 + size * 0.7, size * 0.68, size * 0.3)
                ball(60 - size * 0.39, 3 + size * 0.82, size * 0.78, size * 0.78, body, .snow)
            }
        }
    }

    private static func draw(_ s: FriendSpec, _ parts: Parts) {
        let a = anchors(s.kind)
        func body(_ natural: UInt32) -> NSColor { colour(s) }
        grain = s.kind == "snowman" ? .snow : ["cat", "bunny", "bear", "duck", "yeti"].contains(s.kind) ? .fur : .smooth
        let ctx = NSGraphicsContext.current!.cgContext
        // soft shadow on the ground
        if parts.contains(.shadow) { oval(28, 0, 64, 8, c(0x000020, 0.22)) }
        if parts.contains(.arm) && hasOwnArm(s.kind) { drawArm(s) }
        ctx.saveGState()
        if !parts.contains(.base) { ctx.clip(to: CGRect.zero) }       // only the mouth is wanted from below
        if s.neck == "cape" {
            shape(c(0xC62F45)) { p in
                p.move(to: NSPoint(x: 60 - a.neckW / 2, y: a.neckY + 4))
                p.line(to: NSPoint(x: 60 + a.neckW / 2, y: a.neckY + 4))
                p.line(to: NSPoint(x: 60 + a.neckW / 2 + 20, y: 5))
                p.curve(to: NSPoint(x: 60 - a.neckW / 2 - 20, y: 5), controlPoint1: NSPoint(x: 74, y: 14), controlPoint2: NSPoint(x: 46, y: -2))
            }
        }
        var mouth: (() -> Void)? = nil

        switch s.kind {
        case "snowman":
            let white = body(0xEEF4FF)
            line(40, 62, 14, 76, c(0x7A5232), 2.8)
            line(27, 69, 25, 80, c(0x7A5232), 1.8); line(19, 73, 9, 73, c(0x7A5232), 1.6)
            ball(30, 3, 60, 54, white); contact(40, 38, 40, 18); ball(37, 40, 46, 44, white)
            contact(43, 74, 34, 15); ball(38, 78, 44, 42, white)
            for y in [CGFloat(66), 54, 40] { dot(60, y, 2.8, c(0x1B1D2C)); dot(59.1, y + 1, 0.8, c(0xFFFFFF, 0.8)) }
            mouth = {
                poly([(60, 100), (76, 96), (60, 95)], c(0xFF8A1F))
                for (i, x) in [CGFloat(51), 55.5, 60, 64.5, 69].enumerated() { dot(x, 91 - [0, 2, 2.8, 2, 0][i], 1.3, c(0x2A2D3E)) }
            }
        case "penguin":
            let coat = body(0x2F3A5C)
            poly([(46, 10), (30, 2), (54, 2)], c(0xFF9F1C)); poly([(74, 10), (90, 2), (66, 2)], c(0xFF9F1C))
            shape(coat) { p in p.appendOval(in: NSRect(x: 22, y: 28, width: 16, height: 40)) }
            shape(coat) { p in p.appendOval(in: NSRect(x: 82, y: 28, width: 16, height: 40)) }
            ball(29, 5, 62, 106, coat)
            ball(38, 9, 44, 64, c(0xF4F7FF)); oval(40, 70, 22, 28, c(0xF4F7FF)); oval(58, 70, 22, 28, c(0xF4F7FF))
            mouth = { poly([(53, 76), (67, 76), (60, 68)], c(0xFF9F1C)) }
        case "cat", "bunny", "bear":
            let natural: UInt32 = s.kind == "cat" ? 0xF2A65A : s.kind == "bunny" ? 0xF1ECF4 : 0xB7794A
            let fur = body(natural)
            if s.kind == "cat" {
                let shade = fur.blended(withFraction: 0.3, of: c(0x3A1E10))!
                curve((84, 16), (112, 14), (100, 52), shade, 10.5); curve((84, 17), (111, 15.5), (99.5, 52), fur, 8)
                curve((86, 19), (107, 19), (98.5, 48), c(0xFFFFFF, 0.28), 2.4)
                for k in 0..<3 { line(99 + CGFloat(k % 2), 28 + CGFloat(k) * 8, 106 - CGFloat(k), 30 + CGFloat(k) * 8, shade.withAlphaComponent(0.55), 2.4) }
                poly([(33, 86), (36, 114), (54, 102)], fur); poly([(87, 86), (84, 114), (66, 102)], fur)
                poly([(38, 92), (39, 107), (49, 100)], c(0xFF9EB5)); poly([(82, 92), (81, 107), (71, 100)], c(0xFF9EB5))
            } else if s.kind == "bunny" {
                for x in [CGFloat(40), 64] { ball(x, 90, 16, 48, fur); oval(x + 4.5, 98, 7, 32, c(0xFF9EB5, 0.85)) }
                dot(88, 20, 9, fur.blended(withFraction: 0.5, of: .white)!)
            } else {
                for x in [CGFloat(40), 80] { dot(x, 100, 12, fur); dot(x, 100, 6, c(0xE7B48A)) }
            }
            ball(34, 4, 52, 52, fur); oval(46, 9, 28, 32, c(0xFFF3E6, 0.85))
            ball(30, 49, 60, 54, fur)
            let paw = fur.blended(withFraction: 0.18, of: .white)!
            contact(36, 8, 18, 12); contact(66, 8, 18, 12)
            ball(34, 2, 20, 14, paw); ball(66, 2, 20, 14, paw)
            contact(40, 46, 40, 14)
            mouth = {
                oval(48, 60, 24, 17, c(0xFFF3E6))
                shape(c(s.kind == "bear" ? 0x3A2418 : 0xE86A8A)) { $0.appendOval(in: NSRect(x: 56, y: 70, width: 8, height: 5.5)) }
                curve((60, 70), (58, 61), (53, 65), c(0x3A2418), 1.3); curve((60, 70), (62, 61), (67, 65), c(0x3A2418), 1.3)
                if s.kind == "cat" {
                    for dy in [CGFloat(0), -5] {
                        line(47, 70 + dy, 30, 72 + dy * 1.6, c(0x3A2418, 0.7), 0.8); line(73, 70 + dy, 90, 72 + dy * 1.6, c(0x3A2418, 0.7), 0.8)
                    }
                }
                if s.kind == "bunny" { box(56.5, 59, 7, 6, 1.5, .white); line(60, 59.5, 60, 64.5, c(0x999999), 0.6) }
            }
        case "frog":
            let skin = body(0x6FCF52)
            ball(14, 2, 30, 14, skin); ball(76, 2, 30, 14, skin)
            ball(24, 4, 72, 60, skin)
            for x in [CGFloat(42), 78] { ball(x - 14, 54, 28, 28, skin); dot(x, 68, 9.5, .white) }
            oval(40, 8, 40, 28, c(0xDFF6B0, 0.9))
            mouth = {
                curve((40, 48), (60, 30), (80, 48), c(0x1F4A1A), 2)
                dot(54, 56, 1.3, c(0x1F4A1A)); dot(66, 56, 1.3, c(0x1F4A1A))
            }
        case "duck":
            let down = body(0xFFD93D)
            poly([(46, 8), (36, 2), (56, 2)], c(0xFF8A1F)); poly([(74, 8), (84, 2), (64, 2)], c(0xFF8A1F))
            poly([(82, 34), (102, 48), (86, 20)], down)
            ball(30, 4, 60, 48, down); curve((38, 36), (46, 14), (62, 24), c(0xE0A800, 0.8), 2)
            ball(35, 45, 50, 49, down)
            mouth = { oval(48, 58, 24, 11, c(0xFF8A1F)); line(50, 63.5, 70, 63.5, c(0xC45F00), 0.9) }
        case "ghost":
            let sheet = body(0xF2EEFF)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 28, y: 12))
            p.curve(to: NSPoint(x: 60, y: 110), controlPoint1: NSPoint(x: 24, y: 76), controlPoint2: NSPoint(x: 28, y: 110))
            p.curve(to: NSPoint(x: 92, y: 12), controlPoint1: NSPoint(x: 92, y: 110), controlPoint2: NSPoint(x: 96, y: 76))
            for i in 0..<4 {
                let x = 92 - CGFloat(i) * 16
                p.curve(to: NSPoint(x: x - 16, y: 12), controlPoint1: NSPoint(x: x - 4, y: -1), controlPoint2: NSPoint(x: x - 12, y: -1))
            }
            p.close()
            NSGradient(starting: sheet.blended(withFraction: 0.25, of: c(0x6B5B95))!, ending: sheet)!.draw(in: p, angle: 80)
            oval(14, 40, 20, 13, sheet); oval(86, 40, 20, 13, sheet)
            mouth = { oval(54, 58, 12, 14, c(0x2A1F45)) }
        case "pumpkin":
            let rind = body(0xF28C28)
            curve((60, 76), (58, 90), (72, 92), c(0x4E7A27), 6)
            for (x, w) in [(CGFloat(18), CGFloat(44)), (58, 44), (30, 40), (50, 40), (40, 40)] { ball(x, 4, w, 76, rind) }
            mouth = {
                shape(c(0x5A2200)) { p in
                    p.move(to: NSPoint(x: 40, y: 38)); p.curve(to: NSPoint(x: 80, y: 38), controlPoint1: NSPoint(x: 50, y: 14), controlPoint2: NSPoint(x: 70, y: 14))
                    p.curve(to: NSPoint(x: 40, y: 38), controlPoint1: NSPoint(x: 68, y: 31), controlPoint2: NSPoint(x: 52, y: 31))
                }
                box(50, 28, 7, 6, 1, rind); box(64, 28, 7, 6, 1, rind)
            }
        case "mushroom":
            ball(40, 3, 40, 58, c(0xFFF0DA))
            let cap = body(0xE5484D)
            contact(34, 40, 52, 18)
            let dome = NSBezierPath()
            dome.move(to: NSPoint(x: 18, y: 52))
            dome.curve(to: NSPoint(x: 102, y: 52), controlPoint1: NSPoint(x: 18, y: 112), controlPoint2: NSPoint(x: 102, y: 112))
            dome.curve(to: NSPoint(x: 18, y: 52), controlPoint1: NSPoint(x: 82, y: 42), controlPoint2: NSPoint(x: 38, y: 42))
            NSGradient(colors: [cap.blended(withFraction: 0.45, of: .white)!, cap, cap.blended(withFraction: 0.5, of: c(0x2A0F2A))!],
                       atLocations: [0, 0.5, 1], colorSpace: .sRGB)!.draw(in: dome, relativeCenterPosition: NSPoint(x: -0.4, y: 0.45))
            for (x, y, r) in [(CGFloat(38), CGFloat(68), CGFloat(7)), (64, 84, 9), (86, 62, 6), (56, 58, 4)] { dot(x, y, r, c(0xFFF6EE)) }
            mouth = { curve((53, 27), (60, 19), (67, 27), c(0x5A2E1E), 1.8) }
        case "robot":
            let metal = body(0xAEB9CC)
            let dark = metal.blended(withFraction: 0.45, of: c(0x1B2340))!
            box(40, 2, 14, 16, 4, dark); box(66, 2, 14, 16, 4, dark)
            line(34, 46, 19, 29, dark, 6); dot(19, 28, 6.5, metal)
            box(34, 14, 52, 42, 10, metal); box(45, 24, 30, 20, 5, dark)
            for (i, col) in [c(0xFF5A5F), c(0xFFD23F), c(0x34D399)].enumerated() { dot(51 + CGFloat(i) * 9, 34, 3, col) }
            box(50, 54, 20, 8, 2, dark)
            line(60, 103, 60, 116, dark, 2.4); dot(60, 119, 4.5, c(0xFF5A5F))
            box(31, 60, 58, 45, 13, metal); box(37, 66, 46, 33, 9, c(0x10182F))
            mouth = { stroke(c(0x5CF2E0), 1.8) { $0.move(to: NSPoint(x: 51, y: 74)); $0.curve(to: NSPoint(x: 69, y: 74), controlPoint1: NSPoint(x: 56, y: 69), controlPoint2: NSPoint(x: 64, y: 69)) } }
        case "tree":
            let green = body(0x2E8B57)
            box(52, 2, 16, 16, 3, c(0x7A5232))
            var needle = SeededRandom(seed: 41)
            for (y, w, h) in [(CGFloat(14), CGFloat(82), CGFloat(46)), (40, 66, 44), (68, 48, 42)] {
                let tint = green.blended(withFraction: (y - 14) / 300, of: .white)!
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 60 - w / 2, y: y))
                p.curve(to: NSPoint(x: 60, y: y + h + 8), controlPoint1: NSPoint(x: 60 - w / 5, y: y + h / 2), controlPoint2: NSPoint(x: 60 - 6, y: y + h))
                p.curve(to: NSPoint(x: 60 + w / 2, y: y), controlPoint1: NSPoint(x: 66, y: y + h), controlPoint2: NSPoint(x: 60 + w / 5, y: y + h / 2))
                p.curve(to: NSPoint(x: 60 - w / 2, y: y), controlPoint1: NSPoint(x: 74, y: y - 8), controlPoint2: NSPoint(x: 46, y: y - 8))
                p.close()
                contact(60 - w / 2, y - 9, w, 14)
                NSGradient(colors: [tint.blended(withFraction: 0.28, of: .white)!, tint, tint.blended(withFraction: 0.42, of: c(0x062033))!],
                           atLocations: [0, 0.45, 1], colorSpace: .sRGB)!.draw(in: p, angle: -35)
                ctx.saveGState(); p.addClip()
                for _ in 0..<Int(w * h / 16) {
                    let nx = 60 - w / 2 + needle.unit() * w, ny = y - 4 + needle.unit() * h
                    let out: CGFloat = nx < 60 ? -1 : 1, len = 3 + needle.unit() * 4
                    line(nx, ny, nx + out * len, ny - len * 0.55, (needle.unit() < 0.45 ? c(0xC9F5D2, 0.35) : c(0x06301F, 0.35)), 0.8)
                }
                ctx.restoreGState()
                for k in 0...Int(w / 6) {                                  // ragged lower edge
                    let nx = 60 - w / 2 + CGFloat(k) * 6, sag = 4 * sin(CGFloat(k) / (w / 6) * .pi)
                    line(nx, y - sag + 2, nx + (nx < 60 ? -3 : 3), y - sag - 3 - needle.unit() * 2, tint.blended(withFraction: 0.25, of: c(0x062033))!, 2)
                }
            }
            drawDecor(s.decor)
            mouth = { curve((52, 51), (60, 43), (68, 51), c(0x0E2A19), 1.8) }
        case "yeti":
            let coat = body(0xF3EFE6)
            let hide = coat.blended(withFraction: 0.18, of: c(0x6B6250))!
            ball(30, 1, 26, 17, hide); ball(64, 1, 26, 17, hide)                     // big feet
            ball(22, 26, 20, 46, hide); ball(26, 6, 68, 74, coat)                    // arm and body
            for sgn in [CGFloat(-1), 1] {                                            // little horns
                shape(c(0x8C8478)) { p in
                    p.move(to: NSPoint(x: 60 + sgn * 17, y: 96))
                    p.curve(to: NSPoint(x: 60 + sgn * 33, y: 118), controlPoint1: NSPoint(x: 60 + sgn * 31, y: 96), controlPoint2: NSPoint(x: 60 + sgn * 36, y: 106))
                    p.curve(to: NSPoint(x: 60 + sgn * 9, y: 103), controlPoint1: NSPoint(x: 60 + sgn * 25, y: 108), controlPoint2: NSPoint(x: 60 + sgn * 18, y: 108))
                }
            }
            contact(36, 56, 48, 18); ball(31, 55, 58, 54, coat)
            var hair = SeededRandom(seed: 77)                                        // a shaggy hem of long hairs
            for k in 0..<90 {
                let x = 30 + hair.unit() * 60, y = 18 + hair.unit() * 24, drop = 5 + hair.unit() * 9
                let lean = (x - 60) * 0.09 + (hair.unit() - 0.5) * 4
                curve((x, y), (x + lean * 0.2, y - drop * 0.6), (x + lean, y - drop), (k % 3 == 0 ? hide : c(0xFFFFFF)).withAlphaComponent(0.75), 1.1)
            }
            ball(41, 62, 38, 32, c(0x9FB0BE), .smooth)
            mouth = {
                oval(54, 74, 12, 8, c(0x4C5C6B))
                curve((49, 70), (60, 60), (71, 70), c(0x2E3A46), 1.8)
                poly([(52, 67.5), (56, 66), (53.5, 62.5)], .white); poly([(68, 67.5), (64, 66), (66.5, 62.5)], .white)
            }
        case "gift":
            box(30, 3, 60, 46, 5, c(0xC81D2F)); box(30, 3, 60, 12, 5, c(0x9C1222)); box(26, 44, 68, 15, 5, c(0xE23447))
            box(53, 3, 14, 56, 2, c(0xF6C445)); box(26, 49, 68, 3, 1, c(0xFF8C98, 0.7))
            for sgn in [CGFloat(-1), 1] {
                shape(c(0xF6C445)) { p in
                    p.move(to: NSPoint(x: 60, y: 58))
                    p.curve(to: NSPoint(x: 60 + sgn * 24, y: 68), controlPoint1: NSPoint(x: 60 + sgn * 6, y: 82), controlPoint2: NSPoint(x: 60 + sgn * 28, y: 82))
                    p.curve(to: NSPoint(x: 60, y: 58), controlPoint1: NSPoint(x: 60 + sgn * 20, y: 58), controlPoint2: NSPoint(x: 60 + sgn * 8, y: 56))
                }
            }
            dot(60, 60, 6, c(0xD9A222))
        default: break
        }
        drawClothes(s.clothes, a)
        drawNeck(s.neck, a)
        drawHeld(s.held, a)
        ctx.restoreGState()

        if parts == .arm && !hasOwnArm(s.kind) { drawArm(s) }
        if parts.contains(.eyes) && s.kind != "gift" { drawEyes(s, a) }
        if parts.contains(.mouth) { mouth?() }
        if parts.contains(.face) { drawFace(s.face, a) }
        if parts.contains(.hat) { drawHat(s.hat, a) }
        if parts.contains(.happyEyes) { drawHappyEyes(s) }
        if parts.contains(.laugh) { drawLaugh(s) }
    }

    private static func drawClothes(_ id: String, _ a: Anchors) {
        guard id != "none" else { return }
        let top = a.neckY + 1, low = max(7, a.neckY - 32), t = a.neckW / 2 - 1, b = a.neckW / 2 + 6
        func torso(_ col: NSColor, spread: CGFloat = 0, bottom: CGFloat? = nil) {
            let y = bottom ?? low
            let light = col.blended(withFraction: 0.22, of: .white)!, dark = col.blended(withFraction: 0.32, of: c(0x1C2450))!
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 60 - t, y: top))
            p.curve(to: NSPoint(x: 60 + t, y: top), controlPoint1: NSPoint(x: 60 - t / 2, y: top - 5), controlPoint2: NSPoint(x: 60 + t / 2, y: top - 5))
            p.curve(to: NSPoint(x: 60 + b + spread, y: y), controlPoint1: NSPoint(x: 60 + t + 7, y: top - 8), controlPoint2: NSPoint(x: 60 + b + spread, y: y + 12))
            p.curve(to: NSPoint(x: 60 - b - spread, y: y), controlPoint1: NSPoint(x: 60 + b / 2, y: y - 6), controlPoint2: NSPoint(x: 60 - b / 2, y: y - 6))
            p.curve(to: NSPoint(x: 60 - t, y: top), controlPoint1: NSPoint(x: 60 - b - spread, y: y + 12), controlPoint2: NSPoint(x: 60 - t - 7, y: top - 8))
            NSGradient(colors: [light, col, dark], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!.draw(in: p, angle: -30)
            p.lineWidth = 0.8; dark.setStroke(); p.stroke()
        }
        let mid = (top + low) / 2
        switch id {
        case "sweater":
            torso(c(0xC8323F))
            for k in 0..<8 { let x = 60 - b + 5 + CGFloat(k) * (2 * b - 10) / 8
                line(x, mid - 3, x + (b - 5) / 8, mid + 3, c(0xFFF3E0), 1.8); line(x + (b - 5) / 8, mid + 3, x + (2 * b - 10) / 8, mid - 3, c(0xFFF3E0), 1.8) }
            curve((60 - b + 3, low + 4), (60, low - 2), (60 + b - 3, low + 4), c(0x8E1B26), 2.6)
        case "vest":
            torso(c(0x8A5A36)); poly([(60 - 7, top - 3), (60 + 7, top - 3), (60, low + 4)], c(0xF4E9D8))
            for k in 0..<3 { dot(60 + 6, mid + 8 - CGFloat(k) * 8, 1.7, c(0xF2C14E)) }
        case "dress":
            torso(c(0xE0559B), spread: 12); curve((60 - t, mid + 5), (60, mid), (60 + t, mid + 5), c(0xFFD4E8), 3)
            for (dx, dy) in [(CGFloat(-12), CGFloat(-8)), (2, -12), (15, -7), (-3, 9)] { dot(60 + dx, mid + dy, 1.8, c(0xFFFFFF, 0.9)) }
        case "tutu":
            for k in 0..<3 { for i in 0..<9 { let x = 60 - b - 12 + CGFloat(i) * (2 * b + 24) / 8
                oval(x - 9, low - 3 + CGFloat(k) * 3.5, 18, 11, c([0xFF9ECF, 0xFFC1E0, 0xFFE0F0][k], 0.8)) } }
            box(60 - b + 2, low + 9, 2 * b - 4, 5, 2.5, c(0xD94C93))
        case "suit":
            torso(c(0x252B45)); poly([(60 - 8, top - 3), (60 + 8, top - 3), (60, mid - 2)], c(0xF7F8FC))
            poly([(60 - 3, top - 5), (60 + 3, top - 5), (60 + 1.5, mid + 2), (60, mid - 1), (60 - 1.5, mid + 2)], c(0xC62F45))
            line(60 - 8, top - 3, 60, mid - 2, c(0x4A537A), 1.6); line(60 + 8, top - 3, 60, mid - 2, c(0x4A537A), 1.6); dot(60, mid - 9, 1.6, c(0xAEB6D6))
        case "hoodie":
            torso(c(0x3577D8)); box(60 - 13, low + 3, 26, 11, 5, c(0x2559AC))
            line(60 - 5, top - 4, 60 - 6, mid + 1, c(0xF4F7FF), 1.3); line(60 + 5, top - 4, 60 + 6, mid + 1, c(0xF4F7FF), 1.3)
        case "raincoat":
            torso(c(0xF5C524), spread: 3); line(60, top - 4, 60, low, c(0xB98B00), 1.4)
            for k in 0..<3 { dot(60 + 5, mid + 9 - CGFloat(k) * 9, 2.2, c(0x7A5B00)) }
        case "overalls":
            box(60 - b + 5, low, 2 * b - 10, (top - low) * 0.55, 5, c(0x3E6C9E))
            line(60 - t + 5, top - 1, 60 - b + 10, mid, c(0x3E6C9E), 4.5); line(60 + t - 5, top - 1, 60 + b - 10, mid, c(0x3E6C9E), 4.5)
            box(60 - 9, low + 5, 18, 10, 3, c(0x5688BC)); dot(60 - b + 10, mid - 1, 2, c(0xF2C14E)); dot(60 + b - 10, mid - 1, 2, c(0xF2C14E))
        case "poncho":
            poly([(60 - t, top), (60 + t, top), (60 + b + 12, mid - 3), (60, low - 2), (60 - b - 12, mid - 3)], c(0x2F9E8F))
            line(60 - b - 7, mid - 1, 60, low + 4, c(0xF4D35E), 2.6); line(60 + b + 7, mid - 1, 60, low + 4, c(0xF4D35E), 2.6)
            line(60 - b + 1, mid + 5, 60, low + 13, c(0xEE6C4D), 2.2); line(60 + b - 1, mid + 5, 60, low + 13, c(0xEE6C4D), 2.2)
        case "sash":
            line(60 - t + 2, top - 3, 60 + b - 5, low + 5, c(0xD92E55), 8); line(60 - t + 2, top - 3, 60 + b - 5, low + 5, c(0xFFD95A), 1.6)
            dot(60 + b - 9, low + 9, 5, c(0xE9B824)); dot(60 + b - 9, low + 9, 2.6, c(0xFFE58A))
        case "armour":
            torso(c(0x9AA6BC)); curve((60, top - 5), (60, mid), (60, low), c(0xE8EEF8), 2)
            curve((60 - b + 6, mid), (60, mid - 7), (60 + b - 6, mid), c(0x5D6880), 1.8)
            for x in [60 - t + 5, 60 + t - 5] { dot(x, top - 6, 2, c(0xF2C14E)) }
        default: break
        }
    }

    private static func drawHeld(_ id: String, _ a: Anchors) {
        guard id != "none" else { return }
        let x = max(15, 60 - a.neckW / 2 - 12), y = max(16, a.neckY - 24)
        switch id {
        case "balloon":
            curve((x, y), (x - 14, y + 30), (x - 4, y + 54), c(0xDDE4FF), 1)
            ball(x - 17, y + 52, 26, 32, c(0xFF4D6D), .smooth); poly([(x - 7, y + 53), (x - 1, y + 53), (x - 4, y + 48)], c(0xD92E55))
        case "candycane":
            stroke(.white, 5.5) { $0.move(to: NSPoint(x: x, y: y - 14)); $0.line(to: NSPoint(x: x, y: y + 18))
                $0.curve(to: NSPoint(x: x + 12, y: y + 18), controlPoint1: NSPoint(x: x, y: y + 29), controlPoint2: NSPoint(x: x + 12, y: y + 29)) }
            for k in 0..<5 { let yy = y - 11 + CGFloat(k) * 7; line(x - 2.5, yy, x + 2.5, yy + 3.5, c(0xE0243A), 2.6) }
        case "mug":
            stroke(c(0xC8323F), 3.2) { $0.appendOval(in: NSRect(x: x - 15, y: y - 4, width: 11, height: 11)) }
            box(x - 9, y - 8, 20, 19, 4, c(0xE23B4A)); oval(x - 8, y + 7, 18, 6, c(0x6B3A22)); dot(x - 2, y + 11, 2.4, .white); dot(x + 4, y + 10.5, 2, .white)
            curve((x - 3, y + 16), (x - 9, y + 23), (x - 2, y + 29), c(0xFFFFFF, 0.55), 1.6); curve((x + 5, y + 16), (x + 11, y + 23), (x + 4, y + 30), c(0xFFFFFF, 0.45), 1.6)
        case "flask":
            poly([(x - 4, y + 17), (x + 4, y + 17), (x + 4, y + 7), (x + 13, y - 11), (x - 13, y - 11), (x - 4, y + 7)], c(0xD8F1FF, 0.75))
            poly([(x - 8.5, y - 2), (x + 8.5, y - 2), (x + 12, y - 10), (x - 12, y - 10)], c(0x35D0A0))
            box(x - 5.5, y + 16, 11, 3.5, 1.5, c(0xAFCBE0)); dot(x - 2, y - 6, 1.8, c(0xE5FFF6)); dot(x + 4, y + 1, 1.3, c(0x35D0A0)); line(x - 9, y - 7, x - 4, y + 4, c(0xFFFFFF, 0.8), 1.3)
        case "book":
            box(x - 13, y - 10, 24, 28, 3, c(0x5B3FA6)); box(x - 10, y - 8, 19, 24, 1.5, c(0xF4EEDC)); box(x - 13, y - 10, 22, 28, 3, c(0x6D4BC4)); box(x - 9, y + 6, 14, 5, 1, c(0xF2C14E))
        case "lantern":
            stroke(c(0x3B2F22), 2) { $0.appendOval(in: NSRect(x: x - 5, y: y + 12, width: 10, height: 10)) }
            NSGradient(colors: [c(0xFFD36B, 0.55), c(0xFFD36B, 0)])!.draw(in: NSBezierPath(ovalIn: NSRect(x: x - 22, y: y - 22, width: 44, height: 44)), relativeCenterPosition: .zero)
            box(x - 9, y - 12, 18, 22, 5, c(0xFFC94D)); box(x - 5, y - 8, 10, 14, 4, c(0xFFF3C0)); box(x - 11, y + 8, 22, 5, 2, c(0x3B2F22)); box(x - 11, y - 15, 22, 5, 2, c(0x3B2F22))
        case "flag":
            line(x, y - 16, x, y + 38, c(0x8A5A32), 2.6)
            shape(c(0x3577D8)) { p in p.move(to: NSPoint(x: x, y: y + 37)); p.curve(to: NSPoint(x: x - 13, y: y + 31), controlPoint1: NSPoint(x: x - 5, y: y + 41), controlPoint2: NSPoint(x: x - 8, y: y + 28))
                p.line(to: NSPoint(x: x - 13, y: y + 17)); p.curve(to: NSPoint(x: x, y: y + 21), controlPoint1: NSPoint(x: x - 8, y: y + 15), controlPoint2: NSPoint(x: x - 5, y: y + 25)) }
        case "present":
            box(x - 12, y - 11, 24, 20, 3, c(0x2FA866)); box(x - 14, y + 6, 28, 7, 2, c(0x3CC47B)); box(x - 2.5, y - 11, 5, 24, 1, c(0xF6C445)); dot(x - 4, y + 15, 3.5, c(0xF6C445)); dot(x + 4, y + 15, 3.5, c(0xF6C445))
        case "wand":
            line(x + 6, y - 12, x - 6, y + 22, c(0x4A3560), 3)
            NSGradient(colors: [c(0xFFF3A0, 0.7), c(0xFFF3A0, 0)])!.draw(in: NSBezierPath(ovalIn: NSRect(x: x - 22, y: y + 10, width: 32, height: 32)), relativeCenterPosition: .zero)
            poly([(x - 6, y + 36), (x - 3.5, y + 29), (x + 3, y + 26), (x - 3.5, y + 23), (x - 6, y + 16), (x - 8.5, y + 23), (x - 15, y + 26), (x - 8.5, y + 29)], c(0xFFE24A))
        case "flower":
            curve((x + 2, y - 14), (x - 7, y), (x - 2, y + 18), c(0x3E8A45), 2.4); oval(x - 11, y - 4, 11, 6, c(0x4FA85A))
            for i in 0..<6 { let an = CGFloat(i) * .pi / 3; dot(x - 2 + cos(an) * 7, y + 21 + sin(an) * 7, 5.5, c(0xFF7BAE)) }; dot(x - 2, y + 21, 4.5, c(0xFFD23F))
        case "broom":
            line(x + 8, y + 34, x - 3, y - 4, c(0x8A5A32), 3.4)
            poly([(x - 1, y - 2), (x - 6, y - 4), (x - 17, y - 18), (x + 3, y - 22)], c(0xD9A94A))
            for k in 0..<5 { line(x - 3, y - 4, x - 14 + CGFloat(k) * 4, y - 20, c(0xA87722), 0.9) }; line(x - 8, y - 6, x, y - 3, c(0xC62F45), 3)
        default: break
        }
    }

    /// What hangs on the little tree.
    private static func drawDecor(_ ids: [String]) {
        if ids.contains("snowcaps") {
            for (y, w) in [(CGFloat(17), CGFloat(66)), (43, 52), (71, 36)] {
                for k in 0..<7 { let x = 60 - w / 2 + CGFloat(k) * w / 6; ball(x - 6, y - 2 + (k % 2 == 0 ? 0 : 3), 13, 8, c(0xF4F8FF), .snow) }
            }
        }
        if ids.contains("tinsel") {
            curve((30, 34), (62, 20), (86, 42), c(0xFFD95A), 2.6); curve((38, 62), (64, 50), (80, 68), c(0xE8EEF8), 2.4); curve((46, 88), (62, 80), (72, 94), c(0xFFD95A), 2.2)
        }
        if ids.contains("lights") {
            let cols: [UInt32] = [0xFF5A5F, 0xFFD23F, 0x34D399, 0x3FA9FF, 0xE879F9]
            var k = 0
            for (x0, y0, x1, y1) in [(CGFloat(28), CGFloat(24), CGFloat(90), CGFloat(32)), (36, 52, 84, 60), (45, 80, 75, 86), (52, 102, 69, 104)] {
                for i in 0...5 { let t = CGFloat(i) / 5, x = x0 + (x1 - x0) * t, y = y0 + (y1 - y0) * t - 7 * 4 * t * (1 - t) * 0.5
                    dot(x, y, 4.6, c(cols[k % 5], 0.35)); dot(x, y, 2, c(cols[k % 5])); dot(x - 0.6, y + 0.6, 0.7, .white); k += 1 }
            }
        }
        if ids.contains("baubles") {
            for (x, y, col) in [(CGFloat(36), CGFloat(24), UInt32(0xE23447)), (82, 24, 0xF6C445), (74, 48, 0x3FA9FF), (45, 54, 0xE879F9), (50, 82, 0xF6C445), (68, 92, 0xE23447)] {
                ball(x - 5.5, y - 5.5, 11, 11, c(col), .smooth); box(x - 1.8, y + 4.5, 3.6, 3, 0.8, c(0xE9D9A0))
            }
        }
        if ids.contains("candycanes") {
            for (x, y) in [(CGFloat(48), CGFloat(24)), (72, 26), (56, 66)] {
                stroke(.white, 3) { $0.move(to: NSPoint(x: x, y: y - 7)); $0.line(to: NSPoint(x: x, y: y + 5))
                    $0.curve(to: NSPoint(x: x + 6, y: y + 5), controlPoint1: NSPoint(x: x, y: y + 11), controlPoint2: NSPoint(x: x + 6, y: y + 11)) }
                for k in 0..<3 { line(x - 1.4, y - 5 + CGFloat(k) * 4.5, x + 1.4, y - 3 + CGFloat(k) * 4.5, c(0xE0243A), 1.6) }
            }
        }
        if ids.contains("bows") {
            for (x, y) in [(CGFloat(62), CGFloat(34)), (44, 70), (70, 80)] {
                poly([(x, y), (x - 8, y + 5), (x - 8, y - 4)], c(0xD92E55)); poly([(x, y), (x + 8, y + 5), (x + 8, y - 4)], c(0xD92E55)); dot(x, y, 2.4, c(0x8E1230))
            }
        }
        if ids.contains("presents") {
            for (x, w, col) in [(CGFloat(12), CGFloat(20), UInt32(0x3577D8)), (88, 22, 0xE23447)] {
                box(x, 2, w, 17, 2.5, c(col)); box(x + w / 2 - 2, 2, 4, 17, 0.5, c(0xF6C445)); dot(x + w / 2 - 3, 21, 3, c(0xF6C445)); dot(x + w / 2 + 3, 21, 3, c(0xF6C445))
            }
        }
        if ids.contains("star") {
            NSGradient(colors: [c(0xFFE770, 0.75), c(0xFFE770, 0)])!.draw(in: NSBezierPath(ovalIn: NSRect(x: 40, y: 104, width: 40, height: 40)), relativeCenterPosition: .zero)
            shape(c(0xFFD52E)) { p in
                for i in 0..<10 { let an = CGFloat(i) * .pi / 5 + .pi / 2, r: CGFloat = i % 2 == 0 ? 12 : 5
                    let q = NSPoint(x: 60 + cos(an) * r, y: 124 + sin(an) * r); i == 0 ? p.move(to: q) : p.line(to: q) }
            }
        }
    }

    private static func drawEyes(_ s: FriendSpec, _ a: Anchors) {
        let ink = s.kind == "robot" ? c(0x5CF2E0) : c(0x1E2136)
        let l = 60 - a.eyeGap, r = 60 + a.eyeGap, y = a.eyeY
        if s.face == "hearts" { return }
        func open(_ x: CGFloat) {
            dot(x, y, 3.6, ink)
            if s.kind != "robot" { dot(x - 1.1, y + 1.3, 1.2, .white) }
        }
        func shut(_ x: CGFloat) { curve((x - 4, y + 1), (x, y - 4), (x + 4, y + 1), ink, 1.8) }
        switch s.face {
        case "sleepy": shut(l); shut(r)
        case "wink": open(l); shut(r)
        default: open(l); open(r)
        }
    }

    private static func drawFace(_ id: String, _ a: Anchors) {
        let l = 60 - a.eyeGap, r = 60 + a.eyeGap, y = a.eyeY
        let g = min(a.eyeGap - 1, 9)
        switch id {
        case "glasses":
            for x in [l, r] { stroke(c(0x3A2A20), 1.8) { $0.appendOval(in: NSRect(x: x - g, y: y - g, width: g * 2, height: g * 2)) } }
            line(l + g, y, r - g, y, c(0x3A2A20), 1.8)
        case "shades":
            for x in [l, r] { box(x - g, y - 6, g * 2, 12, 5, c(0x0B0D17)); line(x - g + 3, y + 3, x - 1, y + 3, c(0xFFFFFF, 0.6), 1.4) }
            line(l, y + 3, r, y + 3, c(0x0B0D17), 2.2)
        case "goggles":
            line(60 - a.r - 3, y, 60 + a.r + 3, y, c(0x3A4160), 3)
            box(l - g - 2, y - 9, r - l + g * 2 + 4, 18, 8, c(0x9FE7FF, 0.45))
            stroke(c(0x2BB7C9), 2.2) { $0.appendRoundedRect(NSRect(x: l - g - 2, y: y - 9, width: r - l + g * 2 + 4, height: 18), xRadius: 8, yRadius: 8) }
            line(l - 4, y + 4, l + 2, y + 6, c(0xFFFFFF, 0.9), 1.6)
        case "monocle":
            stroke(c(0xD9A520), 2) { $0.appendOval(in: NSRect(x: r - g, y: y - g, width: g * 2, height: g * 2)) }
            curve((r + g, y - 2), (r + g + 8, y - 18), (r + 2, y - 30), c(0xD9A520), 1)
        case "mustache":
            let my = y - 14
            shape(c(0x3A2418)) { p in
                p.move(to: NSPoint(x: 60, y: my + 3))
                p.curve(to: NSPoint(x: 42, y: my + 3), controlPoint1: NSPoint(x: 54, y: my + 9), controlPoint2: NSPoint(x: 50, y: my - 2))
                p.curve(to: NSPoint(x: 60, y: my - 2), controlPoint1: NSPoint(x: 44, y: my - 8), controlPoint2: NSPoint(x: 55, y: my - 6))
                p.curve(to: NSPoint(x: 78, y: my + 3), controlPoint1: NSPoint(x: 65, y: my - 6), controlPoint2: NSPoint(x: 76, y: my - 8))
                p.curve(to: NSPoint(x: 60, y: my + 3), controlPoint1: NSPoint(x: 70, y: my - 2), controlPoint2: NSPoint(x: 66, y: my + 9))
            }
        case "blush": for x in [l - 6, r + 6] { oval(x - 6, y - 13, 12, 7, c(0xFF5C8A, 0.55)) }
        case "clown": dot(60, y - 8, 6.5, c(0xE5262F)); dot(58, y - 6, 1.8, c(0xFFFFFF, 0.8))
        case "hearts":
            for x in [l, r] {
                shape(c(0xFF2E5B)) { p in
                    p.move(to: NSPoint(x: x, y: y - 6))
                    p.curve(to: NSPoint(x: x, y: y + 3), controlPoint1: NSPoint(x: x - 12, y: y + 1), controlPoint2: NSPoint(x: x - 4, y: y + 10))
                    p.curve(to: NSPoint(x: x, y: y - 6), controlPoint1: NSPoint(x: x + 4, y: y + 10), controlPoint2: NSPoint(x: x + 12, y: y + 1))
                }
            }
        case "beard":
            let top = y - 13
            shape(c(0xF7F7FA, 0.97)) { p in
                p.move(to: NSPoint(x: 60 - a.r * 0.85, y: top + 4))
                p.curve(to: NSPoint(x: 60, y: top - 30), controlPoint1: NSPoint(x: 60 - a.r * 0.8, y: top - 20), controlPoint2: NSPoint(x: 48, y: top - 30))
                p.curve(to: NSPoint(x: 60 + a.r * 0.85, y: top + 4), controlPoint1: NSPoint(x: 72, y: top - 30), controlPoint2: NSPoint(x: 60 + a.r * 0.8, y: top - 20))
                p.curve(to: NSPoint(x: 60 - a.r * 0.85, y: top + 4), controlPoint1: NSPoint(x: 72, y: top - 4), controlPoint2: NSPoint(x: 48, y: top - 4))
            }
        default: break
        }
    }

    private static func drawNeck(_ id: String, _ a: Anchors) {
        let y = a.neckY, half = a.neckW / 2
        func scarf(_ main: NSColor, _ stripe: NSColor?) {
            curve((60 - half, y + 4), (60, y - 7), (60 + half, y + 4), main, 9)
            line(60 + half * 0.35, y - 2, 60 + half * 0.55, max(6, y - 24), main, 9)
            if let stripe {
                for k in 0..<5 {
                    let x = 60 - half + 6 + CGFloat(k) * (a.neckW - 12) / 4
                    let sag = 5.5 * sin(CGFloat(k) / 4 * .pi)
                    line(x, y + 7 - sag, x, y - 1 - sag, stripe, 3)
                }
                line(60 + half * 0.4 - 4, y - 11, 60 + half * 0.4 + 5, y - 10, stripe, 3)
            }
        }
        switch id {
        case "redscarf": scarf(c(0xE23B4A), nil)
        case "stripes": scarf(c(0x2F6BD8), c(0xFFF3C4))
        case "bowtie":
            poly([(60, y - 2), (46, y + 6), (46, y - 10)], c(0xD92E55)); poly([(60, y - 2), (74, y + 6), (74, y - 10)], c(0xD92E55))
            dot(60, y - 2, 4, c(0x8E1230))
        case "tie":
            poly([(55, y + 2), (65, y + 2), (62, y - 5), (58, y - 5)], c(0x2B3A8F))
            poly([(58, y - 5), (62, y - 5), (67, y - 26), (60, y - 33), (53, y - 26)], c(0x3B52C4))
        case "lights":
            curve((60 - half, y + 3), (60, y - 14), (60 + half, y + 3), c(0x1F5C3A), 1.4)
            let cols: [UInt32] = [0xFF5A5F, 0xFFD23F, 0x34D399, 0x3FA9FF, 0xE879F9]
            for k in 0..<5 {
                let t = CGFloat(k) / 4, x = 60 - half + t * a.neckW
                let by = y + 3 - 17 * 2 * t * (1 - t) - 2
                dot(x, by, 5.5, c(cols[k], 0.35)); dot(x, by, 3, c(cols[k]))
            }
        case "medal":
            line(50, y + 3, 60, y - 14, c(0x3B52C4), 4); line(70, y + 3, 60, y - 14, c(0xD92E55), 4)
            dot(60, y - 18, 8, c(0xE9B824)); dot(60, y - 18, 5, c(0xFFD95A))
        case "bell":
            curve((60 - half, y + 3), (60, y - 8), (60 + half, y + 3), c(0xC62F45), 4)
            dot(60, y - 9, 6.5, c(0xF2BC2E)); line(55, y - 11, 65, y - 11, c(0x8A6100), 1.2); dot(60, y - 13, 1.4, c(0x5A3F00))
        case "labcoat":
            let low = max(5, y - 36)
            poly([(60 - half, y + 2), (60 - 3, y - 18), (60 - 3, low), (60 - half - 6, low)], c(0xFDFEFF, 0.96))
            poly([(60 + half, y + 2), (60 + 3, y - 18), (60 + 3, low), (60 + half + 6, low)], c(0xFDFEFF, 0.96))
            line(60 - half, y + 2, 60 - 3, y - 18, c(0xB8C4D9), 1.4); line(60 + half, y + 2, 60 + 3, y - 18, c(0xB8C4D9), 1.4)
            line(60 + 9, y - 18, 60 + 17, y - 18, c(0x3FA9FF), 2.4)
        case "pearls":
            for k in 0..<9 {
                let t = CGFloat(k) / 8
                dot(60 - half + t * a.neckW, y + 3 - 20 * t * (1 - t) * 1.6, 3.2, c(0xFFF8EF))
            }
        case "badge":
            shape(c(0xFF3B5C)) { p in
                let x = 60 + half * 0.35, by = y - 16
                p.move(to: NSPoint(x: x, y: by - 6))
                p.curve(to: NSPoint(x: x, y: by + 3), controlPoint1: NSPoint(x: x - 12, y: by + 1), controlPoint2: NSPoint(x: x - 4, y: by + 10))
                p.curve(to: NSPoint(x: x, y: by - 6), controlPoint1: NSPoint(x: x + 4, y: by + 10), controlPoint2: NSPoint(x: x + 12, y: by + 1))
            }
        default: break
        }
    }

    private static func drawHat(_ id: String, _ a: Anchors) {
        let x = a.headX, t = a.top, r = a.r
        // hats are drawn for a head of half width 24, then stretched to fit
        let k = max(0.85, min(1.35, r / 24))
        NSGraphicsContext.current?.cgContext.saveGState()
        defer { NSGraphicsContext.current?.cgContext.restoreGState() }
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x: x, y: t); ctx.scaleBy(x: k, y: k); ctx.translateBy(x: -x, y: -t)
        switch id {
        case "tophat":
            box(x - 24, t - 6, 48, 7, 3.5, c(0x171A2B)); box(x - 15, t - 2, 30, 30, 4, c(0x232741)); box(x - 15, t + 2, 30, 6, 1, c(0xD92E55))
        case "bobble":
            shape(c(0x3B82F6)) { p in
                p.move(to: NSPoint(x: x - 22, y: t - 6))
                p.curve(to: NSPoint(x: x + 22, y: t - 6), controlPoint1: NSPoint(x: x - 20, y: t + 28), controlPoint2: NSPoint(x: x + 20, y: t + 28))
            }
            box(x - 24, t - 10, 48, 9, 4.5, c(0xE8F1FF)); line(x - 14, t + 7, x + 14, t + 7, c(0xE8F1FF), 3.5); dot(x, t + 21, 7, c(0xFFFFFF))
        case "crown":
            poly([(x - 20, t - 6), (x - 22, t + 18), (x - 10, t + 6), (x, t + 22), (x + 10, t + 6), (x + 22, t + 18), (x + 20, t - 6)], c(0xFFC93C))
            box(x - 20, t - 7, 40, 6, 2, c(0xE0A100))
            for (dx, col) in [(CGFloat(-10), c(0xE5484D)), (0, c(0x3FA9FF)), (10, c(0x34D399))] { dot(x + dx, t - 4, 2.4, col) }
        case "cowboy":
            shape(c(0x9C6B3C)) { p in
                p.move(to: NSPoint(x: x - 34, y: t + 3))
                p.curve(to: NSPoint(x: x + 34, y: t + 3), controlPoint1: NSPoint(x: x - 16, y: t - 14), controlPoint2: NSPoint(x: x + 16, y: t - 14))
                p.curve(to: NSPoint(x: x - 34, y: t + 3), controlPoint1: NSPoint(x: x + 14, y: t - 1), controlPoint2: NSPoint(x: x - 14, y: t - 1))
            }
            box(x - 15, t - 5, 30, 24, 9, c(0xB07C48)); box(x - 15, t - 3, 30, 5, 1, c(0x5A3A1E))
        case "party":
            poly([(x - 16, t - 5), (x + 16, t - 5), (x + 3, t + 32)], c(0x8B5CF6))
            line(x - 9, t + 3, x + 11, t + 8, c(0xFFD23F), 3); line(x - 3, t + 15, x + 7, t + 19, c(0x34D399), 3); dot(x + 3, t + 33, 5, c(0xFF5C8A))
        case "earmuffs":
            curve((x - 25, t - 18), (x, t + 28), (x + 25, t - 18), c(0xE9E4F5), 4)
            dot(x - 25, t - 20, 10, c(0xFF7FB0)); dot(x + 25, t - 20, 10, c(0xFF7FB0))
        case "viking":
            for sgn in [CGFloat(-1), 1] {
                shape(c(0xFFF1D6)) { p in
                    p.move(to: NSPoint(x: x + sgn * 18, y: t - 2))
                    p.curve(to: NSPoint(x: x + sgn * 36, y: t + 22), controlPoint1: NSPoint(x: x + sgn * 34, y: t - 2), controlPoint2: NSPoint(x: x + sgn * 38, y: t + 10))
                    p.curve(to: NSPoint(x: x + sgn * 18, y: t + 8), controlPoint1: NSPoint(x: x + sgn * 28, y: t + 10), controlPoint2: NSPoint(x: x + sgn * 24, y: t + 9))
                }
            }
            shape(c(0x8D99AE)) { p in
                p.move(to: NSPoint(x: x - 22, y: t - 6))
                p.curve(to: NSPoint(x: x + 22, y: t - 6), controlPoint1: NSPoint(x: x - 20, y: t + 24), controlPoint2: NSPoint(x: x + 20, y: t + 24))
            }
            box(x - 23, t - 8, 46, 7, 3, c(0xC9A227))
        case "santa":
            shape(c(0xD7263D)) { p in
                p.move(to: NSPoint(x: x - 21, y: t - 5))
                p.curve(to: NSPoint(x: x + 29, y: t + 11), controlPoint1: NSPoint(x: x - 12, y: t + 30), controlPoint2: NSPoint(x: x + 20, y: t + 32))
                p.curve(to: NSPoint(x: x + 21, y: t - 5), controlPoint1: NSPoint(x: x + 20, y: t + 14), controlPoint2: NSPoint(x: x + 18, y: t + 4))
            }
            box(x - 25, t - 10, 50, 10, 5, c(0xFFFFFF)); dot(x + 29, t + 9, 6.5, c(0xFFFFFF))
        case "elf":
            shape(c(0x1FA55B)) { p in
                p.move(to: NSPoint(x: x - 22, y: t - 4))
                p.curve(to: NSPoint(x: x + 30, y: t + 14), controlPoint1: NSPoint(x: x - 8, y: t + 30), controlPoint2: NSPoint(x: x + 14, y: t + 28))
                p.line(to: NSPoint(x: x + 22, y: t - 4))
            }
            for i in 0..<6 { let bx = x - 22 + CGFloat(i) * 7.4; poly([(bx, t - 3), (bx + 7.4, t - 3), (bx + 3.7, t - 11)], c(0xD7263D)) }
            box(x - 22, t - 5, 44, 6, 2, c(0xD7263D)); dot(x + 31, t + 13, 4.5, c(0xFFD23F))
        case "antlers":
            curve((x - 22, t - 8), (x, t + 8), (x + 22, t - 8), c(0xC62F45), 3.5)
            for sgn in [CGFloat(-1), 1] {
                curve((x + sgn * 10, t - 1), (x + sgn * 12, t + 18), (x + sgn * 26, t + 30), c(0x8A5A32), 3.6)
                line(x + sgn * 13, t + 11, x + sgn * 4, t + 22, c(0x8A5A32), 3)
                line(x + sgn * 18, t + 21, x + sgn * 31, t + 17, c(0x8A5A32), 3)
            }
        case "headphones":
            curve((x - 26, t - 20), (x, t + 30), (x + 26, t - 20), c(0x2A2E44), 5)
            box(x - 33, t - 32, 13, 22, 6, c(0xFF4D7D)); box(x + 20, t - 32, 13, 22, 6, c(0xFF4D7D))
        case "pirate":
            shape(c(0x16181F)) { p in
                p.move(to: NSPoint(x: x - 32, y: t - 4))
                p.curve(to: NSPoint(x: x + 32, y: t - 4), controlPoint1: NSPoint(x: x - 20, y: t + 32), controlPoint2: NSPoint(x: x + 20, y: t + 32))
                p.curve(to: NSPoint(x: x - 32, y: t - 4), controlPoint1: NSPoint(x: x + 12, y: t - 10), controlPoint2: NSPoint(x: x - 12, y: t - 10))
            }
            line(x - 28, t - 4, x + 28, t - 4, c(0xE9B824), 2)
            dot(x, t + 10, 5.5, .white); line(x - 8, t + 1, x + 8, t + 8, .white, 2); line(x - 8, t + 8, x + 8, t + 1, .white, 2)
            dot(x - 2, t + 11, 1.3, c(0x16181F)); dot(x + 2, t + 11, 1.3, c(0x16181F))
        case "grad":
            box(x - 17, t - 8, 34, 13, 4, c(0x151827))
            poly([(x, t + 18), (x - 33, t + 7), (x, t - 3), (x + 33, t + 7)], c(0x252A44))
            dot(x, t + 7, 2.6, c(0xE9B824)); curve((x, t + 7), (x + 24, t + 10), (x + 25, t - 10), c(0xE9B824), 1.8); dot(x + 25, t - 12, 3.5, c(0xE9B824))
        case "witch":
            oval(x - 34, t - 10, 68, 13, c(0x2A1840))
            shape(c(0x3A2358)) { p in
                p.move(to: NSPoint(x: x - 17, y: t - 3)); p.line(to: NSPoint(x: x - 2, y: t + 36))
                p.line(to: NSPoint(x: x + 16, y: t + 28)); p.line(to: NSPoint(x: x + 8, y: t + 25)); p.line(to: NSPoint(x: x + 17, y: t - 3))
            }
            line(x - 15, t + 2, x + 15, t + 2, c(0xF28C28), 4)
        case "flower":
            let fx = x - 14, fy = t - 2
            for i in 0..<6 { let an = CGFloat(i) * .pi / 3; dot(fx + cos(an) * 7.5, fy + sin(an) * 7.5, 6, c(0xFF8FC0)) }
            dot(fx, fy, 5, c(0xFFD23F))
        default: break
        }
    }
}
