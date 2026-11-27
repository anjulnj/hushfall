// Overlay.swift: two see-through, click-through sheets per screen. The "sky" sheet holds the weather, visitors
// and the pile along the bottom, and can sit behind your windows. The "ledge" sheet holds the piles and lights
// on window tops; it is only on screen while there is something to show.
// The moving things are Core Animation layers: macOS animates them itself, so this app stays almost idle.
// Used by: App.swift.
import AppKit
import QuartzCore

let overlayLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

/// "behind", "front" or "everywhere" (see Settings.placement).
var placement = "behind"
/// Just above the desktop icons: visible on the bare desktop, hidden by every window.
let deskLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
var spaceBehaviour: NSWindow.CollectionBehavior {
    let base: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    return placement == "everywhere" ? base.union(.fullScreenAuxiliary) : base
}

private func clearSheet(_ screen: NSScreen, level: NSWindow.Level, root: CALayer) -> NSWindow {
    let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.backgroundColor = .clear
    window.isOpaque = false
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.level = level
    window.collectionBehavior = spaceBehaviour
    window.animationBehavior = .none
    let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
    view.layer = root
    view.wantsLayer = true
    window.contentView = view
    window.setFrame(screen.frame, display: true)
    return window
}

/// Switches off the automatic fade Core Animation adds to every change.
func still(_ work: () -> Void) {
    CATransaction.begin(); CATransaction.setDisableActions(true); work(); CATransaction.commit()
}

/// A pile on its way off a ledge: how far it has let go, and from which end.
struct Slide { var done: CGFloat; var fromRight: Bool; var drift: CGFloat; var lift: CGFloat }

extension Overlay {
    final class Pile {
    var model: PileModel
    var shown: [CGFloat] = []          // what is on screen; it glides towards the model
    var drawn: TimeInterval = 0
    var slide: Slide?                  // sliding off a window that moved
    var movedAt: TimeInterval = 0
    var ledge: Ledge
    let body = CAShapeLayer()
    let shade = CAShapeLayer()
    let rim = CAShapeLayer()
    let holder = CALayer()
    var bits: [CALayer] = []
    var bulbs: [CALayer] = []
    init(model: PileModel, ledge: Ledge) { self.model = model; self.ledge = ledge }
    func remove() { holder.removeFromSuperlayer() }
    }
}

final class Overlay {
    let screen: NSScreen
    let window: NSWindow                   // sky
    let ledgeWindow: NSWindow
    private let root = CALayer()
    private let ledgeRoot = CALayer()
    let floorRoot = CALayer()
    let motes = Motes()
    var swept: [Int: CGFloat] = [:]                 // how far the pointer has gently rolled along each pile
    var onRolled: ((CGPoint) -> Void)?
    let skyRoot = CALayer()                         // lightning, meteors, gathered fireflies
    var santaLayer: CALayer?
    var gathered: CALayer?
    private var sky: UInt32?
    private let glowLayer = CAGradientLayer()
    let skySheet: Surface                  // weather on the sky sheet
    let frontSheet: Surface                // flakes and lumps in front, on the ledge sheet
    var easingDone = true
    let pileRoot = CALayer()
    let visitorRoot = CALayer()
    var piles: [Int: Pile] = [:]
    private(set) var theme: Theme
    private(set) var settings: Settings
    private(set) var eco: Float = 1
    private var plowTimer: Timer?
    private var watching: [NSObjectProtocol] = []
    private var headStart = true

    init(screen: NSScreen, settings: Settings, eco: Float, sky: UInt32? = nil) {
        self.screen = screen
        self.settings = settings
        self.theme = Theme.named(settings.theme)
        self.eco = eco
        self.sky = sky
        skySheet = Surface(size: screen.frame.size)
        frontSheet = Surface(size: screen.frame.size)
        ledgeWindow = clearSheet(screen, level: overlayLevel, root: ledgeRoot)
        window = clearSheet(screen, level: placement == "behind" ? deskLevel : overlayLevel, root: root)
        let b = CGRect(origin: .zero, size: screen.frame.size)
        for l in [floorRoot, pileRoot, visitorRoot, skyRoot] { l.frame = b }
        root.addSublayer(glowLayer)
        root.addSublayer(floorRoot)
        root.addSublayer(skySheet.layer)
        root.addSublayer(visitorRoot)
        root.addSublayer(skyRoot)
        ledgeRoot.addSublayer(pileRoot)
        ledgeRoot.addSublayer(frontSheet.layer)
        applyLook()
        window.orderFrontRegardless()
        // start and stop the weather as soon as a sheet comes into or goes out of view
        for w in [window, ledgeWindow] {
            watching.append(NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
                self?.manageMotes()
            })
        }
    }

    /// The ledge sheet is taken off screen when it would be empty.
    func showLedgeSheet() {
        // "needed" while any window has a pile, or something is flying across this sheet
        let needed = piles.values.contains { !$0.ledge.isFloor && !$0.ledge.spans.isEmpty } || !(pileRoot.sublayers ?? []).isEmpty
            || motes.all.contains { $0.front && !$0.ambient }
        if needed && !ledgeWindow.isVisible { ledgeWindow.order(placement == "behind" ? .above : .below, relativeTo: placement == "behind" ? 0 : window.windowNumber) }
        if !needed && ledgeWindow.isVisible { ledgeWindow.orderOut(nil) }
    }

    // used by the tests
    func peak(of id: Int) -> CGFloat? { piles[id]?.model.peak }
    func surface(of id: Int, atScreenX x: CGFloat) -> CGFloat { piles[id].map { modelHeight($0, atScreenX: x) } ?? 0 }
    var frameGaps: [Double] { motes.intervals }
    func draw(into ctx: CGContext) { root.render(in: ctx); ledgeRoot.render(in: ctx) }
    var levels: (sky: NSWindow.Level, ledge: NSWindow.Level, ledgeShown: Bool) { (window.level, ledgeWindow.level, ledgeWindow.isVisible) }

    func close() {
        plowTimer?.invalidate()
        watching.forEach { NotificationCenter.default.removeObserver($0) }
        watching = []
        stopMotes()
        clearMotes()
        for w in [window, ledgeWindow] { w.orderOut(nil); w.contentView = nil; w.close() }
    }

    func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - screen.frame.minX, y: p.y - screen.frame.minY) }

    // MARK: Settings

    func update(settings s: Settings, eco e: Float, sky newSky: UInt32? = nil) {
        sky = newSky
        let themeChanged = s.theme != settings.theme
        let weatherChanged = themeChanged || s.amount != settings.amount || s.wind != settings.wind || s.size != settings.size
            || s.speed != settings.speed || s.falling != settings.falling || e != eco
        let decorChanged = themeChanged || s.piles != settings.piles || s.depth != settings.depth || s.lights != settings.lights
        settings = s; eco = e; theme = Theme.named(s.theme)
        if themeChanged { scatterFireflies() }
        if themeChanged || decorChanged {
            let ledges = piles.values.map { $0.ledge }
            clearPiles()
            headStart = true
            apply(ledges, quietly: true)
        }
        if weatherChanged || decorChanged { resetWeather() }
        buildGlow()
    }

    private func applyLook() { buildGlow(); resetWeather() }

    private func buildGlow() {
        still {
            let h = min(260, screen.frame.height * 0.28)
            glowLayer.frame = CGRect(x: 0, y: screen.frame.height - h, width: screen.frame.width, height: h)
            let c = NSColor(hex: sky ?? theme.glow)
            glowLayer.colors = [c.withAlphaComponent(0).cgColor, c.withAlphaComponent(0.07).cgColor, c.withAlphaComponent(0.22).cgColor]
            glowLayer.isHidden = !settings.glow
        }
    }

    // MARK: Piles

    private var maxDepth: CGFloat { theme.pileDepth * settings.depth }

    /// Takes the newest ledges: moves piles with their windows, drops them when a window leaves.
    func apply(_ ledges: [Ledge], quietly: Bool = false) {
        let mine = ledges.filter { l in
            screen.frame.contains(CGPoint(x: min(max(l.rect.midX, l.rect.minX + 1), l.rect.maxX - 1),
                                          y: max(l.rect.maxY - 1, screen.frame.minY)))
                || (l.isFloor && abs(l.rect.minX - screen.frame.minX) < 1 && abs(l.rect.maxY - screen.frame.minY) < 1)
        }
        let wanted = settings.piles && theme.pile != .none || settings.lights
        var seen = Set<Int>()
        still {
            if wanted {
                // the Dock and the screen bottom always count; of the windows, the 24 front ones
                let fixed = mine.filter { $0.isFloor || $0.id == Ledge.dockID }
                let windows = mine.filter { !$0.isFloor && $0.id != Ledge.dockID }
                for l in fixed + windows.prefix(24) {
                    seen.insert(l.id)
                    if let p = piles[l.id] {
                        if p.ledge == l { continue }
                        let moved = hypot(l.rect.minX - p.ledge.rect.minX, l.rect.maxY - p.ledge.rect.maxY)
                        let now = CACurrentMediaTime()
                        let quick = moved > 22 || moved > 12 && moved / CGFloat(max(0.008, now - p.movedAt)) > 600
                        if moved > 0.5 { p.movedAt = now }
                        if quick && l.id != Ledge.dockID {            // shaken off, from the trailing end
                            if quietly { p.model.reset() }
                            else { startSlide(p, movedBy: l.rect.minX - p.ledge.rect.minX, dy: l.rect.maxY - p.ledge.rect.maxY) }
                        }
                        if abs(l.rect.width - p.ledge.rect.width) > 3 {
                            var m = newModel(l)
                            let old = p.model.peak
                            if moved <= 22 { m.grow(by: old * 0.8) }
                            p.model = m
                            p.shown = m.heights; p.slide = nil
                        }
                        p.ledge = l
                        redraw(p)
                    } else {
                        let p = Pile(model: newModel(l), ledge: l)
                        if headStart { p.model.grow(by: maxDepth * 0.3) }
                        p.shown = p.model.heights
                        piles[l.id] = p
                        build(p)
                        redraw(p)
                    }
                }
            }
            for (id, p) in piles where !seen.contains(id) {
                piles[id] = nil
                if !quietly { shed(p, drift: 0) }
                p.remove()
            }
        }
        if !mine.isEmpty { headStart = false }
        showLedgeSheet()
        manageMotes()
    }

    private func newModel(_ l: Ledge) -> PileModel {
        PileModel(width: l.rect.width, maxDepth: l.isFloor ? maxDepth * 0.8 : maxDepth, seed: UInt64(bitPattern: Int64(l.id)))
    }

    /// Called twice a second. Costs nothing once every pile is full.
    func grow(seconds: Double) {
        guard settings.piles, theme.pile != .none, settings.falling else { return }
        let amount = theme.growth * CGFloat(seconds * max(0.1, settings.amount))
        still {
            for p in piles.values where !p.ledge.spans.isEmpty && p.slide == nil {
                // a bare ledge catches up quickly at first, so there is something to see within seconds
                let young: CGFloat = p.model.peak < maxDepth * 0.35 ? 4 : 1
                p.model.grow(by: amount * young)
                if Int.random(in: 0..<14) == 0 { sag(p) }
            }
        }
        if !animating { syncPiles() } else { easingDone = false }
    }

    /// Puts the newest heights on screen at once (used when nothing is animating).
    func syncPiles() {
        still {
            for p in piles.values where p.shown != p.model.heights { p.shown = p.model.heights; redraw(p) }
        }
    }

    /// Lets every visible pile glide towards its newest shape, a little each frame.
    func ease(_ dt: CGFloat) {
        let k = 1 - exp(-dt * 7)
        let now = CACurrentMediaTime()
        var done = true
        still {
            for p in piles.values {
                if p.shown.count != p.model.heights.count { p.shown = p.model.heights; redraw(p); continue }
                var far: CGFloat = 0
                for i in p.shown.indices {
                    let d = p.model.heights[i] - p.shown[i]
                    p.shown[i] += d * k
                    far = max(far, abs(d))
                }
                guard far > 0.04 else { continue }
                done = false
                // redrawing a long outline costs a little, so at most 30 times a second per pile
                if now - p.drawn > 0.03 || far > 6 { p.drawn = now; redraw(p) }
            }
        }
        easingDone = done
    }

    func clearPiles() {
        still { piles.values.forEach { $0.remove() }; piles.removeAll() }
        motes.all.removeAll { !$0.ambient }       // the steady weather stays
        showLedgeSheet()
    }

    func emptyPiles() {
        still { for p in piles.values { shed(p, drift: 0); p.model.reset(); p.slide = nil; p.shown = p.model.heights; redraw(p) } }
    }

    /// Parts of piles that can be grabbed with the mouse, in screen coordinates.
    func grabAreas() -> [(id: Int, rect: CGRect)] {
        guard settings.grab, settings.piles, theme.pile != .none, maxDepth >= 5 else { return [] }
        var out: [(Int, CGRect)] = []
        for p in piles.values where p.model.peak > 4.5 && !p.ledge.isFloor && p.ledge.id != Ledge.dockID {
            for s in p.ledge.spans {
                out.append((p.ledge.id, CGRect(x: s.lo, y: p.ledge.top, width: s.width, height: max(12, p.model.peak.rounded()))))
            }
        }
        return out
    }

    func carve(ledge id: Int, atScreenX x: CGFloat) {
        guard let p = piles[id] else { return }
        p.model.carve(at: x - p.ledge.rect.minX, radius: 34)
        if !animating { syncPiles() }
    }

    private func build(_ p: Pile) {
        p.holder.addSublayer(p.body)
        p.holder.addSublayer(p.shade)
        p.holder.addSublayer(p.rim)
        p.rim.fillColor = nil
        let bright = NSColor(hex: theme.pileTop).blended(withFraction: 0.35, of: .white)!
        p.rim.strokeColor = bright.withAlphaComponent(theme.pile == .soft ? 0.95 : 0).cgColor
        p.rim.lineWidth = 1.6
        p.rim.lineJoin = .round
        (p.ledge.isFloor ? floorRoot : pileRoot).addSublayer(p.holder)
        let water = theme.pile == .water
        p.body.fillColor = NSColor(hex: theme.pileTop, alpha: water ? 0.7 : 0.97).cgColor
        p.shade.fillColor = NSColor(hex: theme.pileShade, alpha: water ? 0.45 : 0.55).cgColor
        p.body.shadowColor = NSColor(hex: theme.pileShade).cgColor
        p.body.shadowOpacity = 0.45
        p.body.shadowRadius = 3
        p.body.shadowOffset = CGSize(width: 0, height: -1)
    }

    private func read(_ heights: [CGFloat], _ p: Pile, _ x: CGFloat) -> CGFloat {
        guard !heights.isEmpty else { return 0 }
        let pos = max(0, (x - p.ledge.rect.minX) / PileModel.step)
        let i = min(heights.count - 1, Int(pos))
        let j = min(heights.count - 1, i + 1)
        let t = pos - CGFloat(Int(pos))
        return heights[i] * (1 - t) + heights[j] * t
    }
    /// The height on screen, and the true height the snow has.
    func height(_ p: Pile, atScreenX x: CGFloat) -> CGFloat { read(p.shown, p, x) }
    func modelHeight(_ p: Pile, atScreenX x: CGFloat) -> CGFloat { read(p.model.heights, p, x) }

    private func outline(_ p: Pile, fraction: CGFloat, topOnly: Bool = false) -> CGPath {
        let path = CGMutablePath()
        let baseY = p.ledge.top - screen.frame.minY
        guard (p.shown.max() ?? 0) > 0.6 else { return path }
        let step: CGFloat = theme.pile == .grass ? 3 : 6
        for s in p.ledge.spans {
            var pts: [CGPoint] = []
            var x = s.lo
            var k = 0
            while true {
                let cx = min(x, s.hi)
                var h = height(p, atScreenX: cx) * fraction
                if theme.pile == .grass {            // blades: tall, short, tall
                    let n = abs(sin((cx - p.ledge.rect.minX) * 12.9898)).truncatingRemainder(dividingBy: 1)
                    h *= k % 2 == 0 ? 0.35 : 0.55 + n * 0.75
                }
                // round the two ends
                let end = min(cx - s.lo, s.hi - cx)
                h *= min(1, 0.35 + end / 14)
                pts.append(CGPoint(x: cx - screen.frame.minX, y: baseY + h))
                if cx >= s.hi { break }
                x += step; k += 1
            }
            guard pts.count > 1 else { continue }
            if topOnly {
                path.move(to: pts[0])
            } else {
                path.move(to: CGPoint(x: pts[0].x, y: baseY - 2))
                path.addLine(to: pts[0])
            }
            if theme.pile == .grass {
                pts.dropFirst().forEach { path.addLine(to: $0) }
            } else {
                for i in 1..<pts.count {
                    let mid = CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2)
                    path.addQuadCurve(to: mid, control: pts[i - 1])
                }
                path.addLine(to: pts[pts.count - 1])
            }
            if topOnly { continue }
            let right = pts[pts.count - 1].x, left = pts[0].x
            path.addLine(to: CGPoint(x: right, y: baseY - 2))
            if theme.pile == .soft && !p.ledge.isFloor {          // soft lumps hang just over the edge
                var edge = right
                while edge > left + 1 {
                    let seed = edge + screen.frame.minX - p.ledge.rect.minX
                    let next = max(left, edge - 14 - 24 * abs(sin(seed * 1.913)))       // uneven widths
                    let n = abs(sin((next + screen.frame.minX - p.ledge.rect.minX) * 0.737))
                    let here = height(p, atScreenX: (edge + next) / 2 + screen.frame.minX)
                    path.addQuadCurve(to: CGPoint(x: next, y: baseY - 2),
                                      control: CGPoint(x: (edge + next) / 2, y: baseY - 2 - min(7, here * 0.3) * (0.1 + 1.3 * n * n * n)))
                    edge = next
                }
            }
            path.closeSubpath()
        }
        return path
    }

    func redraw(_ p: Pile) {
        let show = settings.piles && theme.pile != .none
        let full = show ? outline(p, fraction: 1) : CGMutablePath()
        p.body.path = full
        p.body.shadowPath = full
        p.shade.path = show ? outline(p, fraction: 0.45) : nil
        p.rim.path = show && theme.pile == .soft ? outline(p, fraction: 1, topOnly: true) : nil
        if show { scatter(p) }
        if settings.lights { stringLights(p) }
    }

    /// Leaves, petals or crystals lying on a pile. Each is placed once and only shown or hidden afterwards.
    private func scatter(_ p: Pile) {
        // snow caps get a grain; the other scenes have their leaves, petals or crystals
        let kinds = theme.litter.isEmpty ? (theme.pile == .soft && theme.pileTop == 0xFFFFFF ? ["grain"] : []) : theme.litter
        guard !kinds.isEmpty else { return }
        if p.bits.isEmpty {
            var rng = SeededRandom(seed: UInt64(bitPattern: Int64(p.ledge.id &+ 77)))
            var x: CGFloat = 6
            while x < p.ledge.rect.width - 6 && p.bits.count < 70 {
                let img = Art.image(kinds[Int(rng.unit() * CGFloat(kinds.count)) % kinds.count])
                let l = CALayer()
                let k = 0.45 + rng.unit() * 0.35
                l.contents = img
                l.bounds = CGRect(x: 0, y: 0, width: CGFloat(img.width) / 2 * k, height: CGFloat(img.height) / 2 * k)
                l.setAffineTransform(CGAffineTransform(rotationAngle: (rng.unit() - 0.5) * 2.2))
                l.setValue(x, forKey: "offset")
                l.setValue(theme.litter.isEmpty ? rng.unit() * 0.5 - 0.35 : rng.unit(), forKey: "lift")
                p.holder.addSublayer(l)
                p.bits.append(l)
                x += 11 + rng.unit() * 16
            }
        }
        for l in p.bits {
            let x = p.ledge.rect.minX + (l.value(forKey: "offset") as? CGFloat ?? 0)
            let h = height(p, atScreenX: x)
            l.opacity = p.ledge.holds(x) ? Float(max(0, min(1, (h - (theme.litter.isEmpty ? 7 : 1.5)) / 3))) : 0
            let lift = l.value(forKey: "lift") as? CGFloat ?? 0.5
            l.position = local(CGPoint(x: x, y: p.ledge.top + h * (0.45 + lift * 0.55)))
        }
    }

    private static let bulbColours: [UInt32] = [0xFF5A5F, 0xFFD23F, 0x34D399, 0x3FA9FF, 0xE879F9]
    private static var bulbImages: [CGImage] = []

    private func stringLights(_ p: Pile) {
        p.bulbs.forEach { $0.removeFromSuperlayer() }
        p.bulbs = []
        guard !p.ledge.isFloor, p.ledge.id != Ledge.dockID else { return }
        if Overlay.bulbImages.isEmpty {
            Overlay.bulbImages = Overlay.bulbColours.map { hex in
                makeImage(18, 18) { _ in
                    let c = NSColor(hex: hex)
                    NSGradient(colors: [c.withAlphaComponent(0.55), c.withAlphaComponent(0)])!
                        .draw(in: NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: 18, height: 18)), relativeCenterPosition: .zero)
                    c.setFill(); NSBezierPath(ovalIn: NSRect(x: 6.5, y: 5.5, width: 5, height: 7)).fill()
                    NSColor.white.withAlphaComponent(0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: 7.5, y: 9, width: 2, height: 2.4)).fill()
                }
            }
        }
        for s in p.ledge.spans {
            var x = s.lo + 10
            var k = 0
            while x < s.hi - 6 && p.bulbs.count < 48 {
                let l = CALayer()
                l.contents = Overlay.bulbImages[k % Overlay.bulbImages.count]
                l.bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
                l.position = local(CGPoint(x: x, y: p.ledge.top - 4 - 4 * abs(sin(CGFloat(k) * 1.3))))
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 1.0; a.toValue = 0.35
                a.duration = 0.9 + Double(k % 5) * 0.23
                a.autoreverses = true; a.repeatCount = .infinity
                a.timeOffset = Double(k % 7) * 0.31
                l.add(a, forKey: "twinkle")
                p.holder.addSublayer(l)
                p.bulbs.append(l)
                x += 30; k += 1
            }
        }
    }

    // MARK: The snow plow

    /// Drives along the bottom, pushing the snow into a heap. Wheels turn and the exhaust puffs.
    func sendPlow() {
        guard visitorRoot.sublayers?.isEmpty ?? true else { return }
        let img = Art.image("plow")
        let w = CGFloat(img.width) / 2, h = CGFloat(img.height) / 2
        let W = screen.frame.width
        let l = CALayer()
        l.contents = img
        l.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        for k in 0..<3 {
            let wheel = CALayer()
            wheel.contents = Art.image("wheel")
            wheel.frame = CGRect(x: 6 + CGFloat(k) * 29, y: 2, width: 19, height: 19)
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0; turn.toValue = -2 * Double.pi; turn.duration = 0.9; turn.repeatCount = .infinity
            wheel.add(turn, forKey: "turn")
            l.addSublayer(wheel)
        }
        let smoke = CAEmitterLayer()
        smoke.emitterPosition = CGPoint(x: 68, y: 52)
        let puff = CAEmitterCell()
        puff.contents = Art.image("puff"); puff.contentsScale = 2
        puff.birthRate = 5; puff.lifetime = 1.4; puff.velocity = 28; puff.velocityRange = 10
        puff.emissionLongitude = .pi * 0.65; puff.emissionRange = 0.4; puff.scale = 0.5; puff.scaleSpeed = 0.6; puff.alphaSpeed = -0.65
        smoke.emitterCells = [puff]
        l.addSublayer(smoke)
        // it stops beside the Dock, or near the right edge if the Dock is hidden, so its heap stays in view
        let endX = piles[Ledge.dockID].map { max(w, $0.ledge.rect.minX - screen.frame.minX - w / 2 - 14) } ?? W - w
        let duration = Double((endX + w) / 75)
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -w; move.toValue = endX; move.duration = duration
        move.fillMode = .forwards; move.isRemovedOnCompletion = false
        move.timingFunction = CAMediaTimingFunction(controlPoints: 0.35, 0.05, 0.55, 1)
        let bob = CABasicAnimation(keyPath: "transform.rotation.z")
        bob.fromValue = -0.022; bob.toValue = 0.022; bob.duration = 0.18; bob.autoreverses = true; bob.repeatCount = .infinity
        still { l.position = CGPoint(x: -w, y: h / 2 - 2); visitorRoot.addSublayer(l) }
        l.add(move, forKey: "cross")
        l.add(bob, forKey: "bob")
        let began = CACurrentMediaTime()
        plowTimer?.invalidate()
        plowTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let done = min(1, (CACurrentMediaTime() - began) / duration)
            let x = -w + (endX + w) * CGFloat(done) + w / 2
            if let floor = self.piles.values.first(where: { $0.ledge.isFloor }) {
                floor.model.clear(upTo: x)
                floor.model.heap(at: x + 14, radius: 34, height: 10 + 24 * CGFloat(done))
                if !self.animating { self.syncPiles() }
                // snow flies off the blade
                let at = CGPoint(x: (l.presentation()?.position.x ?? x) + w / 2 + self.screen.frame.minX, y: self.screen.frame.minY + 18)
                if done < 0.97 { for _ in 0..<2 { self.throwLump(at: at, velocity: CGVector(dx: .random(in: 50...150), dy: .random(in: 70...170)), snow: 1.4, origin: Int.min) } }
            }
            if done >= 1 { t.invalidate() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 1.5) { l.removeFromSuperlayer() }
    }
}
