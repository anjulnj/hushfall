// Friends.swift: the characters on screen. Each is a small window of its own, so it can be clicked and
// dragged while everything around it stays usable. They are built from separate moving pieces (body, arm,
// eyes, mouth, hat) that macOS animates itself. Also the balls pulled out of piles.
// Used by: App.swift, Wardrobe.swift.
import AppKit
import QuartzCore

/// Where a friend is standing: which ledge, and how far from its left end.
private struct Perch { var ledge: Int; var offset: CGFloat; var rect: CGRect }

/// A view that reports mouse drags. All dragging in Hushfall goes through this.
final class DragView: NSView {
    var down: ((NSPoint) -> Void)?
    var drag: ((NSPoint) -> Void)?
    var up: ((NSPoint) -> Void)?
    var menuMaker: (() -> NSMenu)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { down?(NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { drag?(NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { up?(NSEvent.mouseLocation) }
    override func menu(for event: NSEvent) -> NSMenu? { menuMaker?() }
}

func floatingPanel(_ frame: NSRect, level: Int) -> NSPanel {
    let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isReleasedWhenClosed = false
    p.backgroundColor = .clear
    p.isOpaque = false
    p.hasShadow = false
    p.hidesOnDeactivate = false
    p.level = NSWindow.Level(rawValue: overlayLevel.rawValue + level)
    p.collectionBehavior = spaceBehaviour
    p.animationBehavior = .none
    return p
}

/// What a friend does when you click it.
enum Reaction: String, CaseIterable {
    case tickle, wave, jump, spin, dance, restyle, love, sneeze, nap

    var words: [String] {
        switch self {
        case .tickle: return ["hehehe!", "that tickles!", "stop it, haha!"]
        case .wave: return ["Hi!", "Hello!", "Hey you!", "Good to see you!"]
        case .jump: return ["Wheee!", "Boing!"]
        case .spin: return ["Look at me!", "Twirl!"]
        case .dance: return ["Dance break!", "La la la"]
        case .restyle: return ["Ta-da!", "New look!", "How do I look?"]
        case .love: return ["Aww!", "You're the best!"]
        case .sneeze: return ["Aah… choo!"]
        case .nap: return ["zZz…", "Five more minutes…"]
        }
    }
}

// MARK: - One friend

final class Friend: NSObject {
    static let scale: CGFloat = 0.82
    static let size = CGSize(width: 176, height: 214)           // room for jumping, waving and speech

    var spec: FriendSpec            // kind "ball" for a loose ball
    var balls = 0
    var ballSize: CGFloat = 22
    let window: NSPanel
    private let view = DragView()
    private let stage = CALayer()          // moves the whole friend inside its window (peeking)
    private let holder = CALayer()         // fixed size
    private let actor = CALayer()          // reactions bounce, turn and squash this
    private let shadow = CALayer()
    private let base = CALayer(), arm = CALayer(), eyes = CALayer(), happy = CALayer()
    private let mouth = CALayer(), laugh = CALayer(), face = CALayer(), hat = CALayer()
    fileprivate var perch: Perch?
    var carry: Friend?                                     // what the yeti is holding above his head
    private var bubble: CALayer?
    var isBall: Bool { spec.kind == "ball" }
    var isHeld = false
    var spotlight = false { didSet { settleLevel() } }    // kept in front while you are dressing it
    var overWindows = true                                 // for peeking
    var quiet = false { didSet { settleLevel() } }         // part of something that started by itself: stays behind
    private(set) var isPeeking = false
    private var mover: CADisplayLink?
    private var movement: ((CFTimeInterval) -> Void)?
    private var count = 0                                  // gives every added movement its own name
    var act = 0                                // goes up when a new act starts, so old ones give up
    private(set) var lastReaction: Reaction?
    private var clicks: [TimeInterval] = []

    /// x of the middle and y of the feet, in screen coordinates.
    var foot: CGPoint {
        get { CGPoint(x: window.frame.midX, y: window.frame.minY + 3) }
        set { window.setFrameOrigin(NSPoint(x: newValue.x - Friend.size.width / 2, y: newValue.y - 3)) }
    }

    init(spec: FriendSpec) {
        self.spec = spec
        window = floatingPanel(NSRect(origin: .zero, size: Friend.size), level: 2)
        let root = CALayer()
        view.frame = NSRect(origin: .zero, size: Friend.size)
        view.layer = root
        view.wantsLayer = true
        let canvas = CGRect(origin: .zero, size: FriendArt.canvas)
        super.init()
        stage.bounds = CGRect(origin: .zero, size: Friend.size)
        stage.anchorPoint = CGPoint(x: 0.5, y: 0); stage.position = CGPoint(x: Friend.size.width / 2, y: 0)
        for l in [holder, actor] {
            l.bounds = canvas
            l.anchorPoint = CGPoint(x: 0.5, y: 0)
        }
        holder.position = CGPoint(x: Friend.size.width / 2, y: 0)
        holder.transform = CATransform3DMakeScale(Friend.scale, Friend.scale, 1)
        actor.position = CGPoint(x: canvas.width / 2, y: 0)
        root.addSublayer(stage)
        stage.addSublayer(holder)
        holder.addSublayer(shadow)
        holder.addSublayer(actor)
        window.contentView = view
    }

    // MARK: Drawing

    private func place(_ layer: CALayer, _ piece: (image: CGImage, rect: CGRect)?, turnsAt point: CGPoint? = nil) {
        guard let piece else { layer.contents = nil; return }
        layer.contents = piece.image
        layer.bounds = CGRect(origin: .zero, size: piece.rect.size)
        let p = point ?? CGPoint(x: piece.rect.midX, y: piece.rect.midY)
        layer.anchorPoint = CGPoint(x: (p.x - piece.rect.minX) / piece.rect.width, y: (p.y - piece.rect.minY) / piece.rect.height)
        layer.position = p
    }

    func redraw(theme: Theme) {
        still {
            let all = [base, arm, eyes, happy, mouth, laugh, face, hat]
            all.forEach { $0.removeAllAnimations(); $0.removeFromSuperlayer(); $0.contents = nil }
            place(shadow, FriendArt.trimmed(makeImage(FriendArt.canvas.width, FriendArt.canvas.height) { _ in
                NSColor(hex: 0x000020, alpha: 0.22).setFill(); NSBezierPath(ovalIn: NSRect(x: 28, y: 0, width: 64, height: 8)).fill()
            }))
            if isBall {
                place(base, FriendArt.trimmed(FriendArt.renderBalls(count: balls, size: ballSize, top: theme.pileTop, shade: theme.pileShade)))
                actor.addSublayer(base)
                return
            }
            let a = FriendArt.anchors(spec.kind)
            place(base, FriendArt.piece(spec, .base))
            place(arm, FriendArt.piece(spec, .arm), turnsAt: FriendArt.shoulder(spec.kind))
            place(eyes, FriendArt.piece(spec, .eyes), turnsAt: CGPoint(x: 60, y: a.eyeY))
            place(happy, FriendArt.piece(spec, .happyEyes))
            place(mouth, FriendArt.piece(spec, .mouth))
            place(laugh, FriendArt.piece(spec, .laugh))
            place(face, FriendArt.piece(spec, .face))
            place(hat, FriendArt.piece(spec, .hat), turnsAt: CGPoint(x: 60, y: a.top))
            let own = FriendArt.hasOwnArm(spec.kind)
            let order = own ? [arm, base, mouth, eyes, happy, laugh, face, hat] : [base, mouth, eyes, happy, laugh, face, arm, hat]
            order.forEach { actor.addSublayer($0) }
            arm.opacity = own ? 1 : 0          // the others only reach out to wave
            happy.opacity = 0
            laugh.opacity = 0
        }
        if !isBall { live() }
    }

    /// The small movements that never stop. They repeat inside macOS and cost this app nothing.
    private func live() {
        let breathe = CABasicAnimation(keyPath: "transform.scale.y")
        breathe.fromValue = 1.0; breathe.toValue = 1.025
        breathe.duration = 1.7 + Double.random(in: 0...0.8); breathe.autoreverses = true; breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        base.add(breathe, forKey: "breathe")
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = [1, 1, 0.08, 1, 1]
        blink.keyTimes = [0, 0.90, 0.925, 0.95, 1]
        blink.duration = Double.random(in: 3.2...6.0); blink.repeatCount = .infinity
        blink.timeOffset = Double.random(in: 0...3)
        eyes.add(blink, forKey: "blink")
    }

    /// Eyes follow the pointer.
    func look(at point: CGPoint) {
        guard !isBall, eyes.contents != nil else { return }
        let a = FriendArt.anchors(spec.kind)
        let eye = CGPoint(x: foot.x, y: foot.y + a.eyeY * Friend.scale)
        let dx = point.x - eye.x, dy = point.y - eye.y
        let d = max(1, hypot(dx, dy)), reach = min(2.6, d / 60)
        let target = CGPoint(x: 60 + dx / d * reach, y: a.eyeY + dy / d * reach * 0.7)
        if hypot(target.x - eyes.position.x, target.y - eyes.position.y) > 0.3 { eyes.position = target }
    }

    // MARK: Animation helpers

    /// Movements are added on top of each other ("additive"), so a new one blends with the one still
    /// playing instead of cutting it off. Values are given as for a friend at rest.
    private func keys(_ layer: CALayer, _ path: String, _ values: [Any], _ seconds: Double, times: [Double]? = nil, key: String? = nil) {
        let a = CAKeyframeAnimation(keyPath: path)
        a.duration = seconds
        if let times { a.keyTimes = times.map { NSNumber(value: $0) } }
        a.values = values
        var name = key ?? path
        if path.hasPrefix("transform") && layer !== bubble {
            let rest: Double = path.hasPrefix("transform.scale") ? 1 : 0
            a.values = values.map { (($0 as? NSNumber)?.doubleValue ?? ($0 as? Double) ?? Double(($0 as? CGFloat) ?? 0)) - rest }
            a.isAdditive = true
            count += 1
            name += "#\(count)"
        }
        // a smooth curve through the poses: speed carries on from one to the next
        if times == nil && values.count > 2 && path.hasPrefix("transform") { a.calculationMode = .cubic }
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(a, forKey: name)
    }
    /// A springy settle, as of something soft and a bit heavy.
    private func spring(_ layer: CALayer, _ path: String, from: CGFloat, stiffness: CGFloat = 260, damping: CGFloat = 11) {
        let a = CASpringAnimation(keyPath: path)
        a.fromValue = from; a.toValue = 0; a.isAdditive = true
        a.mass = 1; a.stiffness = stiffness; a.damping = damping
        a.duration = a.settlingDuration
        count += 1
        layer.add(a, forKey: "spring#\(count)")
    }
    private func showFor(_ seconds: Double, _ layer: CALayer) { keys(layer, "opacity", [1, 1], seconds) }
    private func hideFor(_ seconds: Double, _ layer: CALayer) { keys(layer, "opacity", [0, 0], seconds) }
    private func laughing(_ seconds: Double) {
        guard spec.face != "hearts" else { return }
        hideFor(seconds, eyes); showFor(seconds, happy)
        if spec.kind != "pumpkin" { showFor(seconds, laugh) }
    }

    private func waveArm(_ seconds: Double) {
        let own = FriendArt.hasOwnArm(spec.kind)
        if !own {
            showFor(seconds, arm)
            keys(arm, "transform.scale", [0.2, 1.1, 1, 1, 0.2], seconds, times: [0, 0.12, 0.18, 0.88, 1])
        }
        let up: CGFloat = own ? 1.15 : 0.55
        keys(arm, "transform.rotation.z", [0, up, up - 0.55, up, up - 0.55, up, up - 0.55, up, 0], seconds)
        keys(actor, "transform.rotation.z", [0, 0.07, -0.02, 0.06, 0], seconds, key: "lean")
    }

    /// Lands: squashes, springs back, and the hat follows a moment later.
    func hop(_ strength: CGFloat = 1) {
        spring(actor, "transform.scale.y", from: -0.2 * strength)
        spring(actor, "transform.scale.x", from: 0.14 * strength)
        spring(hat, "transform.translation.y", from: 6 * strength, stiffness: 150, damping: 8)
        spring(hat, "transform.rotation.z", from: 0.07 * strength, stiffness: 90, damping: 5)
    }

    private func leap(_ height: CGFloat, _ seconds: Double) {
        keys(actor, "transform.scale.y", [1, 0.8, 1.14, 1.04, 1.1, 0.8, 1.04, 1], seconds, key: "squash")
        keys(actor, "transform.scale.x", [1, 1.15, 0.9, 0.98, 0.94, 1.15, 0.98, 1], seconds, key: "stretch")
        keys(actor, "transform.translation.y", [0, 0, height * 0.7, height, height * 0.7, 0, 0, 0], seconds, key: "leap")
        keys(shadow, "transform.scale", [1, 1.1, 0.7, 0.55, 0.7, 1.1, 1, 1], seconds)
        keys(hat, "transform.translation.y", [0, -2, 0, 7, 9, -3, 1, 0], seconds, key: "bounce")
    }

    /// Small pictures that float up and fade: hearts, notes, sparkles.
    private func float(_ name: String, count: Int, from y: CGFloat) {
        for i in 0..<count {
            let img = Art.image(name)
            let l = CALayer()
            l.contents = img
            l.bounds = CGRect(x: 0, y: 0, width: CGFloat(img.width) / 2, height: CGFloat(img.height) / 2)
            let start = CGPoint(x: Friend.size.width / 2 + CGFloat.random(in: -38...38), y: y + CGFloat.random(in: -14...14))
            l.position = start; l.opacity = 0
            view.layer?.addSublayer(l)
            let delay = Double(i) * 0.14
            let rise = CABasicAnimation(keyPath: "position")
            rise.fromValue = start; rise.toValue = CGPoint(x: start.x + CGFloat.random(in: -22...22), y: start.y + CGFloat.random(in: 38...62))
            let fade = CAKeyframeAnimation(keyPath: "opacity"); fade.values = [0, 1, 1, 0]
            let grow = CAKeyframeAnimation(keyPath: "transform.scale"); grow.values = [0.3, 1.1, 0.9, 0.7]
            let g = CAAnimationGroup()
            g.animations = [rise, fade, grow]; g.duration = 1.2; g.beginTime = CACurrentMediaTime() + delay
            l.add(g, forKey: "float")
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 1.25) { l.removeFromSuperlayer() }
        }
    }

    /// A speech bubble above the head.
    func say(_ text: String, seconds: Double = 1.8, lean: CGFloat = 0) {
        bubble?.removeFromSuperlayer()
        let font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
        let w = min(Friend.size.width - 8, ceil((text as NSString).size(withAttributes: [.font: font]).width) + 20), h: CGFloat = 26
        let img = makeImage(w, h + 7) { _ in
            let p = NSBezierPath(roundedRect: NSRect(x: 1, y: 7, width: w - 2, height: h - 1), xRadius: 12, yRadius: 12)
            p.move(to: NSPoint(x: w / 2 - 6, y: 8)); p.line(to: NSPoint(x: w / 2, y: 1)); p.line(to: NSPoint(x: w / 2 + 6, y: 8))
            NSColor(white: 1, alpha: 0.97).setFill(); p.fill()
            let style = NSMutableParagraphStyle(); style.alignment = .center
            (text as NSString).draw(in: NSRect(x: 0, y: 11, width: w, height: 17),
                                    withAttributes: [.font: font, .foregroundColor: NSColor(hex: 0x1E2136), .paragraphStyle: style])
        }
        let l = CALayer()
        l.contents = img
        l.anchorPoint = CGPoint(x: 0.5, y: 0)
        l.bounds = CGRect(x: 0, y: 0, width: w, height: h + 7)
        let head = isBall ? 60 : FriendArt.anchors(spec.kind).top + (spec.hat == "none" ? 10 : 30)
        let x = min(max(Friend.size.width / 2 + lean, w / 2 + 2), Friend.size.width - w / 2 - 2)
        l.position = CGPoint(x: x, y: min(Friend.size.height - h - 10, head * Friend.scale + 4))
        l.opacity = 0
        view.layer?.addSublayer(l)
        bubble = l
        keys(l, "opacity", [0, 1, 1, 0], seconds, times: [0, 0.08, 0.88, 1])
        keys(l, "transform.scale", [0.4, 1.12, 1, 1], seconds, times: [0, 0.1, 0.17, 1])
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { l.removeFromSuperlayer() }
    }

    // MARK: Reactions

    /// Clicked: pick something fun. Clicking fast over and over tickles.
    @discardableResult
    func react(_ wanted: Reaction? = nil, theme: Theme) -> Reaction {
        let now = CACurrentMediaTime()
        clicks = clicks.filter { now - $0 < 2 } + [now]
        var r = wanted ?? Reaction.allCases.filter { $0 != lastReaction }.randomElement()!
        if wanted == nil && clicks.count >= 3 { r = .tickle }
        lastReaction = r
        // what is still moving is left to finish; only the face starts afresh
        for l in [eyes, happy, mouth, laugh] { l.removeAnimation(forKey: "opacity") }
        let headY = FriendArt.anchors(spec.kind).top * Friend.scale
        var words = r.words.randomElement()!
        if r == .tickle && clicks.count >= 4 { words = "stop it, haha!" }
        switch r {
        case .tickle:
            laughing(1.5)
            keys(actor, "transform.rotation.z", [0, 0.16, -0.16, 0.14, -0.14, 0.11, -0.11, 0.07, -0.05, 0], 1.2, key: "wiggle")
            keys(actor, "transform.scale.y", [1, 0.9, 1.06, 0.9, 1.06, 0.92, 1.04, 0.95, 1], 1.2, key: "squash")
            keys(hat, "transform.rotation.z", [0, -0.2, 0.2, -0.18, 0.18, -0.1, 0], 1.3, key: "bounce")
        case .wave:
            waveArm(1.8); hop()
        case .jump:
            laughing(0.9); leap(34, 0.95)
        case .spin:
            keys(actor, "transform.scale.x", [1, 0.05, -1, -0.05, 1, 0.05, -1, -0.05, 1], 1.1, key: "turn")
            leap(14, 1.1)
        case .dance:
            laughing(2.2); waveArm(2.2)
            keys(actor, "transform.rotation.z", [0, 0.2, -0.2, 0.2, -0.2, 0.2, -0.2, 0], 2.2, key: "sway")
            keys(actor, "transform.translation.y", [0, 12, 0, 12, 0, 12, 0, 12, 0, 12, 0, 12, 0], 2.2, key: "leap")
            float("note", count: 6, from: headY)
        case .restyle:
            keys(actor, "transform.scale.x", [1, 0.05, 1.15, 0.95, 1], 0.6, key: "turn")
            spec.hat = FriendArt.hats.filter { $0.id != spec.hat }.randomElement()!.id
            spec.face = Bool.random() ? "none" : FriendArt.faces.randomElement()!.id
            spec.neck = FriendArt.necks.randomElement()!.id
            if Int.random(in: 0..<3) == 0 { spec.tint = Int.random(in: 0..<FriendArt.tints.count) }
            spec.clothes = Bool.random() ? "none" : FriendArt.outfits.randomElement()!.id
            spec.held = Bool.random() ? "none" : FriendArt.helds.randomElement()!.id
            if spec.kind == "tree" { spec.decor = FriendArt.decorations.map { $0.id }.filter { _ in Bool.random() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self else { return }
                redraw(theme: theme)
                keys(actor, "transform.scale.x", [0.05, 1.15, 0.95, 1], 0.4, key: "turn")
            }
            float("spark", count: 9, from: headY - 30)
        case .love:
            laughing(1.6); leap(10, 0.7); float("heartRed", count: 6, from: headY)
        case .sneeze:
            hideFor(0.9, eyes); showFor(0.9, happy)
            keys(actor, "transform.rotation.z", [0, 0.16, 0.22, -0.28, -0.1, 0], 1.1, times: [0, 0.35, 0.55, 0.65, 0.8, 1], key: "wiggle")
            keys(actor, "transform.scale.y", [1, 1.06, 1.1, 0.78, 1.04, 1], 1.1, times: [0, 0.35, 0.55, 0.65, 0.8, 1], key: "squash")
            keys(hat, "transform.translation.y", [0, 0, 0, 18, -2, 0], 1.2, times: [0, 0.35, 0.55, 0.72, 0.9, 1], key: "bounce")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.float("puff", count: 4, from: headY - 24) }
        case .nap:
            hideFor(2.6, eyes); showFor(2.6, happy)
            keys(actor, "transform.rotation.z", [0, 0.12, 0.15, 0.12, 0.15, 0.12, 0], 2.6, key: "sway")
            keys(actor, "transform.scale.y", [1, 0.92, 0.96, 0.92, 0.96, 1], 2.6, key: "squash")
        }
        say(words, seconds: r == .nap || r == .dance ? 2.4 : 1.7)
        return r
    }

    /// Something small to do while nobody is clicking.
    func idle(_ which: Int) {
        guard !isBall else { return }
        switch which % 4 {
        case 0: waveArm(1.5)
        case 1: keys(actor, "transform.rotation.z", [0, 0.09, 0.09, -0.09, -0.09, 0], 2.2, key: "sway")
        case 2: leap(12, 0.7)
        default: keys(hat, "transform.rotation.z", [0, 0.12, -0.08, 0], 0.8, key: "bounce")
        }
    }

    // MARK: Moving about

    func stopMoving() { mover?.invalidate(); mover = nil; movement = nil }
    var isMoving: Bool { mover != nil }
    @objc private func screenRefreshed(_ link: CADisplayLink) { movement?(link.targetTimestamp) }

    /// Moves the window along `path` (0...1), once for every refresh of the screen, and only while moving.
    private func move(_ seconds: Double, _ path: @escaping (CGFloat) -> CGPoint, done: @escaping () -> Void) {
        stopMoving()
        let began = CACurrentMediaTime()
        movement = { [weak self] time in
            guard let self else { return }
            let k = CGFloat(max(0, min(1, (time - began) / seconds)))
            foot = path(k)
            carry?.foot = CGPoint(x: foot.x, y: foot.y + 92)
            if k >= 1 { stopMoving(); done() }
        }
        // the screen's beat, not the window's: the window may start or end beyond the edge
        guard let screen = window.screen ?? NSScreen.screens.first else { done(); return }
        let link = screen.displayLink(target: self, selector: #selector(screenRefreshed(_:)))
        link.add(to: .main, forMode: .common)
        mover = link
        // a window nobody can see gets no refreshes: make sure the journey still ends
        let mine = link
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.25) { [weak self, weak mine] in
            guard let self, mine != nil, mover === mine else { return }
            movement?(began + seconds)
        }
    }

    func fall(to targetY: CGFloat, seconds: Double, landed: @escaping () -> Void) {
        let start = foot
        move(seconds, { k in CGPoint(x: start.x, y: start.y + (targetY - start.y) * k * k) }, done: landed)
    }

    func walk(to x: CGFloat, speed: Double = 42, done: @escaping () -> Void) {
        let start = foot
        let seconds = Double(abs(x - start.x)) / speed
        guard seconds > 0.2 else { done(); return }
        let steps = max(2, Int(seconds * (speed > 60 ? 4.5 : 3.2)))
        keys(actor, "transform.rotation.z", (0...steps * 2).map { $0 % 2 == 0 ? 0 : ($0 % 4 == 1 ? 0.12 : -0.12) }, seconds, key: "waddle")
        keys(actor, "transform.translation.y", (0...steps * 2).map { $0 % 2 == 0 ? 0 : 5 }, seconds, key: "leap")
        move(seconds * 1.15, { k in
            let eased = speed > 300 ? k : k * k * (3 - 2 * k) * 0.55 + k * 0.45
            return CGPoint(x: start.x + (x - start.x) * eased, y: start.y)
        }, done: { [weak self] in self?.hop(0.35); done() })
    }

    /// A jump from where it is to `target`.
    func jumpTo(_ target: CGPoint, seconds: Double, done: @escaping () -> Void) {
        let start = foot
        let crouch = 0.17, total = seconds + crouch, wait = CGFloat(crouch / total)
        // crouch first, stretch on the way up, lean into the flight, squash on landing
        keys(actor, "transform.scale.y", [1, 0.78, 1.17, 1.02, 1.08, 1], total, times: [0, crouch / total * 0.9, crouch / total + 0.14, 0.65, 0.9, 1])
        keys(actor, "transform.scale.x", [1, 1.16, 0.9, 0.99, 0.95, 1], total, times: [0, crouch / total * 0.9, crouch / total + 0.14, 0.65, 0.9, 1])
        keys(actor, "transform.rotation.z", [0, (target.x > start.x ? 0.1 : -0.1), (target.x > start.x ? -0.2 : 0.2), 0], total, times: [0, 0.16, 0.5, 1])
        move(total, { k in
            let f = max(0, (k - wait) / (1 - wait))
            return CGPoint(x: start.x + (target.x - start.x) * f, y: start.y + (target.y - start.y) * f + 90 * 4 * f * (1 - f))
        }, done: { [weak self] in self?.hop(); done() })
    }

    // MARK: Peeking round the edge of the screen

    /// How far the friend is pushed past the edge, and how it tilts: hidden (0), half out (0.5), out (1).
    private func peekPose(_ left: Bool, _ shown: CGFloat) -> (x: CGFloat, turn: CGFloat) {
        let sign: CGFloat = left ? -1 : 1
        let x: CGFloat = shown <= 0 ? Friend.size.width / 2 + 75 : shown < 1 ? 12 : -26
        let turn: CGFloat = shown <= 0 ? 0.55 : shown < 1 ? 0.42 : 0.24
        return (sign * x, sign * turn)
    }

    /// Looks round the edge, watches, comes further out, waves "Hi!". Then it hides again (or `stay`s out).
    /// The window must already be flush with that edge.
    func peek(fromLeft left: Bool, hello: String, stay: Bool, done: @escaping () -> Void) {
        act += 1
        let mine = act
        isPeeking = true
        let gone = peekPose(left, 0), half = peekPose(left, 0.5), out = peekPose(left, 1)
        let nudge: CGFloat = left ? -6 : 6
        var x: [CGFloat] = [gone.x, half.x + nudge, half.x, half.x, out.x - nudge, out.x]
        var turn: [CGFloat] = [gone.turn, half.turn * 1.15, half.turn, half.turn, out.turn * 0.7, out.turn]
        var times: [Double] = [0, 0.7, 1.0, 1.9, 2.2, 2.4]
        let total: Double
        if stay {
            total = 3.2
            x.append(out.x); turn.append(out.turn); times.append(total)
        } else {
            total = 5.6
            x += [out.x, half.x, gone.x]; turn += [out.turn, half.turn, gone.turn]; times += [4.4, 4.7, total]
        }
        let t = times.map { NSNumber(value: $0 / total) }
        still { stage.transform = CATransform3DIdentity; shadow.opacity = 0 }
        for (path, values) in [("transform.translation.x", x), ("transform.rotation.z", turn)] {
            let a = CAKeyframeAnimation(keyPath: path)
            a.values = values; a.keyTimes = t; a.duration = total
            a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1)
            a.fillMode = .forwards; a.isRemovedOnCompletion = false
            stage.add(a, forKey: path)
        }
        // look towards the middle of the screen, then at you
        let inward: CGFloat = left ? 3 : -3
        let glance = CAKeyframeAnimation(keyPath: "position.x")
        glance.values = [60, 60 + inward, 60 + inward, 60 - inward * 0.6, 60]
        glance.keyTimes = [0, 0.25, 0.5, 0.7, 1]; glance.duration = 2.0; glance.beginTime = CACurrentMediaTime() + 0.5
        eyes.add(glance, forKey: "glance")
        func later(_ s: Double, _ work: @escaping (Friend) -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
                if let self, self.act == mine { work(self) }
            }
        }
        later(2.2) { f in
            f.waveArm(1.7); f.laughing(1.2)
            f.say(hello, seconds: 1.7, lean: left ? 22 : -22)
        }
        later(total) { _ in done() }
    }

    /// Ends a peek and stands the friend up straight.
    func standUp() {
        isPeeking = false
        still {
            stage.removeAllAnimations()
            stage.transform = CATransform3DIdentity
            shadow.opacity = 1
        }
    }

    /// Giggles and ducks away.
    func duck(fromLeft left: Bool, done: @escaping () -> Void) {
        act += 1
        let mine = act
        let now = stage.presentation()?.value(forKeyPath: "transform.translation.x") as? CGFloat ?? peekPose(left, 0.5).x
        let gone = peekPose(left, 0)
        say("hehe, bye!", seconds: 0.9, lean: left ? 22 : -22)
        laughing(1.2)
        let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
        a.values = [now, now, gone.x]; a.keyTimes = [0, 0.65, 1]; a.duration = 1.2
        a.fillMode = .forwards; a.isRemovedOnCompletion = false
        stage.add(a, forKey: "transform.translation.x")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in if self?.act == mine { done() } }
    }

    /// Used by the tests to look at a laughing, waving friend.
    func holdPose() {
        still {
            [base, arm, eyes, shadow].forEach { $0.removeAllAnimations() }
            arm.opacity = 1; arm.transform = CATransform3DMakeRotation(0.55, 0, 0, 1)
            eyes.opacity = 0; happy.opacity = 1; laugh.opacity = 1
        }
    }
    func draw(into ctx: CGContext) { view.layer?.render(in: ctx) }

    // MARK: Level and mouse

    /// A friend standing at the bottom of the screen stays behind your windows (unless you chose "in front").
    func settleLevel() {
        let onFloor = (perch?.ledge ?? 0) <= Ledge.floorBase
        let low: Bool
        if isHeld { low = false }
        else if quiet { low = placement == "behind" }
        else if spotlight { low = false }
        else if isPeeking { low = !overWindows }
        else { low = placement == "behind" && onFloor && !isMoving }
        let level = NSWindow.Level(rawValue: (low ? deskLevel : overlayLevel).rawValue + 2)
        if window.level != level { window.level = level }
    }

    func hit(from vx: CGFloat) {
        guard !isPeeking else { return }
        let push: CGFloat = vx > 0 ? -0.3 : 0.3
        keys(actor, "transform.rotation.z", [0, push, -push * 0.5, push * 0.25, 0], 0.7, key: "wiggle")
        keys(actor, "transform.scale.y", [1, 0.85, 1.08, 0.97, 1], 0.55, key: "squash")
        hideFor(0.8, eyes); showFor(0.8, happy)
        if let hello = ["Oof!", "Hey!", "Got me!", "Brr, cold!", "Haha!"].randomElement() { say(hello, seconds: 0.9) }
    }

    /// Winds up and throws.
    func throwing(towards right: Bool) {
        waveArm(0.7)
        let s: CGFloat = right ? 1 : -1
        keys(actor, "transform.rotation.z", [0, 0.22 * s, -0.28 * s, 0], 0.55, times: [0, 0.35, 0.6, 1], key: "lean")
    }

    func hook(_ crowd: FriendCrowd) {
        var start = NSPoint.zero, origin = NSPoint.zero, travelled: CGFloat = 0, last = NSPoint.zero
        var trail: [(at: NSPoint, time: TimeInterval)] = []
        view.down = { [unowned self] p in
            start = p; last = p; origin = window.frame.origin; travelled = 0
            trail = [(p, CACurrentMediaTime())]
        }
        view.drag = { [unowned self] p in
            travelled += hypot(p.x - last.x, p.y - last.y); last = p
            let now = CACurrentMediaTime()
            trail = trail.filter { now - $0.time < 0.12 } + [(p, now)]
            guard travelled > 4 else { return }
            if !isHeld {                       // picked up
                act += 1; isHeld = true; stopMoving(); standUp(); perch = nil; settleLevel()
                if !isBall {
                    say("whoa!", seconds: 1.0)
                    let swing = CABasicAnimation(keyPath: "transform.rotation.z")
                    swing.fromValue = -0.17; swing.toValue = 0.17; swing.duration = 0.28; swing.autoreverses = true; swing.repeatCount = .infinity
                    actor.add(swing, forKey: "dangle")
                }
            }
            window.setFrameOrigin(NSPoint(x: origin.x + p.x - start.x, y: origin.y + p.y - start.y))
        }
        view.up = { [unowned self, unowned crowd] p in
            if isHeld {
                isHeld = false
                actor.removeAnimation(forKey: "dangle")
                // let go while moving fast: a ball is thrown
                if isBall, let first = trail.first {
                    let dt = CGFloat(max(0.016, CACurrentMediaTime() - first.time))
                    let v = CGVector(dx: (p.x - first.at.x) / dt, dy: (p.y - first.at.y) / dt)
                    if hypot(v.dx, v.dy) > 420 { crowd.throwBall(self, velocity: v); return }
                }
                if isBall { crowd.roll(self, by: travelled) }
                crowd.adopt(self)
                crowd.drop(self)
            } else {
                crowd.clicked(self)
            }
        }
        view.menuMaker = { [unowned self, unowned crowd] in
            let m = NSMenu()
            if !isBall {
                m.addItem(ActionItem("Dress up…") { crowd.adopt(self); crowd.onDress?(self) })
                let tricks = NSMenuItem(title: "Do a trick", action: nil, keyEquivalent: "")
                tricks.submenu = NSMenu()
                for r in Reaction.allCases {
                    tricks.submenu?.addItem(ActionItem(r.rawValue.capitalized) { crowd.perform(r, self) })
                }
                m.addItem(tricks)
            }
            m.addItem(ActionItem("Say goodbye") { crowd.remove(self) })
            return m
        }
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, key: String = "", checked: Bool = false, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }
    required init(coder: NSCoder) { fatalError("not used") }
    @objc private func fire() { run() }
}

// MARK: - All of them

final class FriendCrowd {
    static let limit = 14
    private(set) var friends: [Friend] = []
    var peekers: [Friend] = []                      // only visiting; they are not saved
    private(set) var ledges: [Ledge] = []
    var projectiles: [Projectile] = []
    var fighting = false
    var raid: Friend?                               // the yeti, while he is about
    weak var stolen: Friend?
    var onBurst: ((CGPoint) -> Void)?
    var onTrail: ((CGPoint) -> Void)?
    var theme: Theme
    var onDress: ((Friend) -> Void)?
    var onChange: (() -> Void)?
    var onRemove: ((Friend) -> Void)?
    private(set) var visible = true
    private var idleTimer: Timer?

    init(theme: Theme) { self.theme = theme }

    // MARK: Adding and removing

    /// Puts a friend straight onto the screen with a little pop.
    @discardableResult
    func add(_ spec: FriendSpec, at point: CGPoint, balls: Int = 0, ballSize: CGFloat = 22) -> Friend? {
        if friends.count >= FriendCrowd.limit { return nil }
        let f = Friend(spec: spec)
        f.balls = balls; f.ballSize = ballSize
        f.hook(self)
        f.foot = point
        f.redraw(theme: theme)
        friends.append(f)
        if visible { f.window.orderFrontRegardless() }
        f.hop()
        restIdle()
        return f
    }

    /// A visitor you picked up or dressed becomes one of yours.
    func adopt(_ f: Friend) {
        guard let i = peekers.firstIndex(where: { $0 === f }), friends.count < FriendCrowd.limit else { return }
        peekers.remove(at: i)
        f.act += 1; f.standUp()
        friends.append(f)
        restIdle()
    }

    func remove(_ f: Friend) {
        if f === raid { raid = nil; if let s = stolen { stolen = nil; s.isHeld = false; drop(s) } }
        onRemove?(f)
        f.act += 1; f.stopMoving()
        f.window.orderOut(nil)
        friends.removeAll { $0 === f }
        peekers.removeAll { $0 === f }
        restIdle()
        onChange?()
    }

    func removeAll() {
        for f in friends + peekers { onRemove?(f); f.act += 1; f.stopMoving(); f.window.orderOut(nil) }
        friends = []; peekers = []
        stopGames()
        restIdle()
        onChange?()
    }

    func setVisible(_ v: Bool) {
        visible = v
        if !v {
            peekers.forEach { $0.act += 1; $0.stopMoving(); $0.window.orderOut(nil) }; peekers = []
            if let s = stolen { s.isHeld = false }
            stopGames()
        }
        friends.forEach { v ? $0.window.orderFrontRegardless() : $0.window.orderOut(nil) }
        restIdle()
    }

    private func stopGames() {
        projectiles.forEach { $0.end() }; projectiles = []
        fighting = false; raid = nil; stolen = nil
        friends.forEach { $0.spotlight = false; $0.quiet = false }
    }

    /// For "slow motion": slows what macOS animates inside each friend.
    func setPace(_ pace: Float) { (friends + peekers).forEach { $0.window.contentView?.layer?.speed = pace } }

    func updateSpaces() { friends.forEach { $0.window.collectionBehavior = spaceBehaviour; $0.settleLevel() } }

    func setTheme(_ t: Theme) {
        theme = t
        friends.filter { $0.isBall }.forEach { $0.redraw(theme: t) }
    }

    // MARK: Clicks, looking and idling

    func clicked(_ f: Friend) {
        if f === raid { shoo(f) }
        else if f.spec.kind == "gift" { open(f) }
        else if peekers.contains(where: { $0 === f }) {
            let left = f.window.frame.midX < (f.window.screen?.frame.midX ?? 0)
            f.duck(fromLeft: left) { [weak self, weak f] in if let self, let f { self.remove(f) } }
        } else if f.isBall {
            f.hop()
        } else {
            perform(nil, f)
        }
    }

    func perform(_ r: Reaction?, _ f: Friend) {
        if f.react(r, theme: theme) == .restyle { onChange?() }
    }

    func look(at point: CGPoint) { (friends + peekers).forEach { $0.look(at: point) } }

    /// Every few seconds one friend does something by itself. The timer exists only while there are friends.
    private func restIdle() {
        let needed = visible && friends.contains { !$0.isBall }
        if !needed { idleTimer?.invalidate(); idleTimer = nil; return }
        guard idleTimer == nil else { return }
        let t = Timer(timeInterval: 3.4, repeats: true) { [weak self] _ in self?.idleStep() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        idleTimer = t
    }

    private func idleStep() {
        guard let f = friends.filter({ !$0.isBall && !$0.isHeld && !$0.isMoving && !$0.isPeeking && !$0.spotlight && $0.spec.kind != "gift" }).randomElement() else { return }
        let pick = Int.random(in: 0..<6)
        if pick >= 4 { stroll(f) } else { f.idle(pick) }
    }

    /// A short walk along whatever it is standing on.
    func stroll(_ f: Friend) {
        guard let p = f.perch, let l = ledges.first(where: { $0.id == p.ledge }),
              let span = l.spans.first(where: { f.foot.x >= $0.lo && f.foot.x <= $0.hi }), span.width > 90 else { f.idle(1); return }
        let x = min(max(f.foot.x + CGFloat.random(in: 50...130) * (Bool.random() ? 1 : -1), span.lo + 30), span.hi - 30)
        f.walk(to: x) { [weak f] in
            guard let f else { return }
            f.perch = Perch(ledge: l.id, offset: x - l.rect.minX, rect: l.rect)
        }
    }

    // MARK: Peeking and arriving

    /// A window against the left or right edge of a screen, somewhere in its lower half.
    private func atEdge(_ f: Friend, left: Bool, screen: NSScreen) {
        let v = screen.visibleFrame
        let y = v.minY + CGFloat.random(in: 0.04...0.45) * v.height
        f.window.setFrameOrigin(NSPoint(x: left ? screen.frame.minX : screen.frame.maxX - Friend.size.width, y: y))
    }

    private static let greetings = ["Hi!", "Peekaboo!", "Hello there!", "Psst… hi!", "How's it going?", "You've got this!", "Tea break?"]

    /// Somebody looks round the side of the screen, says hi and goes again.
    @discardableResult
    func peek(_ spec: FriendSpec, overWindows: Bool) -> Friend? {
        guard visible, peekers.isEmpty, let screen = NSScreen.main ?? NSScreen.screens.first else { return nil }
        let f = Friend(spec: spec)
        f.hook(self)
        f.overWindows = overWindows || placement != "behind"
        f.redraw(theme: theme)
        let left = Bool.random()
        atEdge(f, left: left, screen: screen)
        peekers.append(f)
        f.peek(fromLeft: left, hello: FriendCrowd.greetings.randomElement()!, stay: false) { [weak self, weak f] in
            if let self, let f { self.remove(f) }
        }
        f.settleLevel()
        f.window.orderFrontRegardless()
        return f
    }

    /// A new friend peeks in, says hi, then hops onto the screen and stays.
    @discardableResult
    func spawn(_ spec: FriendSpec) -> Friend? {
        guard friends.count < FriendCrowd.limit, NSScreen.screens.first != nil else { return nil }
        let f = Friend(spec: spec)
        f.hook(self)
        f.redraw(theme: theme)
        friends.append(f)
        comeBack(f, say: "Hi!")
        restIdle()
        return f
    }

    /// One of your friends comes in from the side of the screen.
    func comeBack(_ f: Friend, say hello: String) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let left = Bool.random()
        f.isHeld = false; f.perch = nil; f.stopMoving()
        atEdge(f, left: left, screen: screen)
        f.peek(fromLeft: left, hello: hello, stay: true) { [weak self, weak f] in
            guard let self, let f else { return }
            let inward: CGFloat = left ? 1 : -1
            // stand up where the tilted pose had put the feet, so nothing jumps
            f.standUp()
            f.foot = CGPoint(x: f.foot.x + inward * 26, y: f.foot.y)
            let x = (left ? screen.frame.minX : screen.frame.maxX) + inward * CGFloat.random(in: 130...330)
            let ground = ledges.filter { $0.holds(x) && $0.top <= f.foot.y + 20 }.max { $0.top < $1.top }
            let y = (ground?.top ?? screen.frame.minY) - 2
            f.jumpTo(CGPoint(x: x, y: y), seconds: 0.7) { [weak self, weak f] in
                guard let self, let f else { return }
                if let g = ground { f.perch = Perch(ledge: g.id, offset: x - g.rect.minX, rect: g.rect) }
                f.quiet = false
                drop(f)
            }
        }
        f.settleLevel()
        if visible { f.window.orderFrontRegardless() }
    }

    // MARK: Standing

    /// Lets a friend that is in the air come down onto the first ledge below it.
    func drop(_ f: Friend) {
        let foot = f.foot
        let below = ledges.filter { $0.holds(foot.x) && $0.top <= foot.y + 14 }
        guard let land = below.max(by: { $0.top < $1.top }) else { onChange?(); return }
        let target = CGPoint(x: foot.x, y: land.top - 2)
        f.perch = Perch(ledge: land.id, offset: foot.x - land.rect.minX, rect: land.rect)
        let height = max(0, foot.y - target.y)
        let landed = { [weak self, weak f] in
            guard let self, let f else { return }
            f.settleLevel()
            if height > 20 { f.hop(min(1.4, 0.5 + height / 400)) }
            self.merge(f)
            self.onChange?()
        }
        if height < 3 { f.foot = target; landed(); return }
        f.fall(to: target.y, seconds: min(0.8, 0.12 + Double(sqrt(height)) / 42), landed: landed)
        f.settleLevel()                    // in front while it is in the air
    }

    /// Friends ride along with their window, and come down when it leaves.
    func follow(_ new: [Ledge]) {
        ledges = new
        for f in friends where !f.isHeld {
            guard let p = f.perch else { continue }
            if let l = new.first(where: { $0.id == p.ledge }) {
                if l.isFloor || l.rect == p.rect && (l.holds(f.foot.x) || f.isMoving) { continue }
                let moved = hypot(l.rect.minX - p.rect.minX, l.top - p.rect.maxY)
                let x = l.rect.minX + p.offset
                if l.id == Ledge.dockID || moved < 90 && l.holds(x) {
                    f.stopMoving()
                    f.foot = CGPoint(x: min(max(x, l.rect.minX + 8), l.rect.maxX - 8), y: l.top - 2)
                    f.perch = Perch(ledge: l.id, offset: p.offset, rect: l.rect)
                    continue
                }
            }
            f.perch = nil
            drop(f)
        }
    }

    // MARK: Balls

    /// A ball gets bigger the further it is rolled.
    func roll(_ f: Friend, by distance: CGFloat) {
        f.ballSize = min(f.balls > 1 ? 46 : 54, f.ballSize + distance * 0.06)
        f.redraw(theme: theme)
    }

    /// A ball dropped onto another one stacks; three make a friend.
    private func merge(_ f: Friend) {
        guard f.isBall, let other = friends.first(where: {
            $0 !== f && $0.isBall && abs($0.foot.x - f.foot.x) < 34 && abs($0.foot.y - f.foot.y) < 60
        }) else { return }
        let total = f.balls + other.balls
        let keep = other.balls >= f.balls ? other : f
        let gone = keep === other ? f : other
        keep.balls = total
        keep.ballSize = min(46, max(f.ballSize, other.ballSize))
        remove(gone)
        if total >= 3 {
            keep.spec = FriendSpec(kind: theme.friend, neck: theme.friend == "snowman" ? "redscarf" : "none",
                                   decor: theme.friend == "tree" ? ["star", "baubles"] : [])
            keep.balls = 0
            keep.redraw(theme: theme)
            keep.react(.wave, theme: theme)
            restIdle()
        } else {
            keep.redraw(theme: theme)
            keep.hop()
        }
    }

    // MARK: Saving

    var saved: [SavedFriend] {
        friends.filter { !$0.isBall && $0.spec.kind != "gift" }.map {
            SavedFriend(kind: $0.spec.kind, hat: $0.spec.hat, face: $0.spec.face, neck: $0.spec.neck,
                        tint: $0.spec.tint, x: Double($0.foot.x), clothes: $0.spec.clothes, held: $0.spec.held, decor: $0.spec.decor)
        }
    }

    /// Friends from last time are simply there again, at the bottom of the screen.
    func restore(_ list: [SavedFriend]) {
        guard let screen = NSScreen.screens.first else { return }
        for s in list {
            let x = min(max(CGFloat(s.x), screen.frame.minX + 60), screen.frame.maxX - 60)
            if let f = add(FriendSpec(kind: s.kind, hat: s.hat, face: s.face, neck: s.neck, tint: s.tint,
                                      clothes: s.clothes ?? "none", held: s.held ?? "none", decor: s.decor ?? []),
                           at: CGPoint(x: x, y: screen.frame.minY - 2)) { drop(f) }
        }
    }
}

/// Invisible strips over the piles: pressing on one scoops out a ball.
final class GrabStrips {
    private var panels: [NSPanel] = []
    private var current: [CGRect] = []
    private var busy = false
    var onScoop: ((Int, NSPoint) -> Friend?)?
    weak var crowd: FriendCrowd?

    func show(_ areas: [(id: Int, rect: CGRect)]) {
        if busy { return }
        let rects = areas.map { $0.rect }
        if rects == current { return }
        current = rects
        while panels.count < areas.count {
            let p = floatingPanel(.zero, level: 1)
            let v = DragView()
            v.wantsLayer = true
            // almost invisible: a fully clear window would let the click fall through
            v.layer?.backgroundColor = NSColor(white: 1, alpha: 0.012).cgColor
            p.contentView = v
            panels.append(p)
        }
        for (i, p) in panels.enumerated() {
            guard i < areas.count else { p.orderOut(nil); continue }
            let area = areas[i]
            p.setFrame(area.rect, display: false)
            if let v = p.contentView as? DragView {
                var ball: Friend?
                var last = NSPoint.zero, travelled: CGFloat = 0
                v.down = { [unowned self] pt in
                    busy = true; last = pt; travelled = 0
                    ball = onScoop?(area.id, pt)
                    ball?.isHeld = true
                }
                v.drag = { [unowned self] pt in
                    let d = hypot(pt.x - last.x, pt.y - last.y); travelled += d; last = pt
                    guard let b = ball else { return }
                    if travelled > 14 { crowd?.roll(b, by: travelled); travelled = 0 }
                    b.foot = CGPoint(x: pt.x, y: pt.y - b.ballSize / 2)
                }
                v.up = { [unowned self] _ in
                    busy = false
                    if let b = ball { b.isHeld = false; crowd?.drop(b) }
                    ball = nil
                }
            }
            p.orderFrontRegardless()
        }
    }

    func hide() { current = []; panels.forEach { $0.orderOut(nil) } }

    /// Throws the strips away, so new ones are made with the current settings.
    func reset() { hide(); panels = [] }
}
