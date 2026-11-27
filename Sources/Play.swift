// Play.swift: the games: throwing snowballs, snowball fights, the yeti who is after your snowman,
// and the presents Santa drops. Used by: App.swift, Friends.swift.
import AppKit
import QuartzCore

/// A snowball (or leaf ball ...) in the air. It exists only for the second or so that it flies.
final class Projectile: NSObject {
    let window: NSPanel
    var at: CGPoint
    var velocity: CGVector
    weak var thrower: Friend?
    weak var target: Friend?
    var link: CADisplayLink?
    var last: CFTimeInterval = 0
    var step: ((CGFloat) -> Void)?
    var trail: CAEmitterLayer?
    var life: CGFloat = 0

    init(image: CGImage, size: CGFloat, at: CGPoint, velocity: CGVector, quiet: Bool = false) {
        self.at = at; self.velocity = velocity
        window = floatingPanel(NSRect(x: at.x - size / 2, y: at.y - size / 2, width: size, height: size), level: 3)
        window.ignoresMouseEvents = true
        if quiet && placement == "behind" { window.level = NSWindow.Level(rawValue: deskLevel.rawValue + 3) }
        let v = NSView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        let l = CALayer()
        l.contents = image; l.frame = v.bounds
        v.layer = l; v.wantsLayer = true
        window.contentView = v
        super.init()
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0; spin.toValue = velocity.dx > 0 ? -2 * Double.pi : 2 * Double.pi; spin.duration = 0.5; spin.repeatCount = .infinity
        l.add(spin, forKey: "spin")
        window.orderFrontRegardless()
    }

    func start() {
        guard let screen = window.screen ?? NSScreen.screens.first else { return }
        let link = screen.displayLink(target: self, selector: #selector(refreshed(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    @objc private func refreshed(_ link: CADisplayLink) {
        let dt = last > 0 ? link.targetTimestamp - last : 1.0 / 60
        last = link.targetTimestamp
        step?(CGFloat(min(0.05, dt)))
    }

    func end() { link?.invalidate(); link = nil; step = nil; window.orderOut(nil) }
}

extension FriendCrowd {
    static let gravity: CGFloat = 900

    private func ballImage(_ size: CGFloat) -> CGImage {
        let whole = FriendArt.renderBalls(count: 1, size: size, top: theme.pileTop, shade: theme.pileShade)
        return FriendArt.trimmed(whole)?.image ?? whole
    }

    /// The middle of a friend, where a ball hits.
    func chest(of f: Friend) -> CGPoint { CGPoint(x: f.foot.x, y: f.foot.y + 48) }

    // MARK: Throwing

    /// Sends a ball flying. It bursts on a friend, on a ledge or at the bottom.
    @discardableResult
    func fly(from: CGPoint, velocity: CGVector, size: CGFloat, thrower: Friend? = nil, target: Friend? = nil) -> Projectile {
        let p = Projectile(image: ballImage(size), size: size * 0.82, at: from, velocity: velocity, quiet: thrower?.quiet ?? false)
        p.thrower = thrower; p.target = target
        projectiles.append(p)
        p.step = { [weak self, weak p] dt in
            guard let self, let p else { return }
            advance(p, dt)
            if p.life > 0.04, Int(p.life * 60) % 3 == 0 { onTrail?(p.at) }
        }
        p.start()
        return p
    }

    /// A ball you flung with the mouse.
    func throwBall(_ f: Friend, velocity: CGVector) {
        let from = CGPoint(x: f.foot.x, y: f.foot.y + f.ballSize * 0.4)
        let size = f.ballSize
        remove(f)
        let limit: CGFloat = 1800, speed = max(1, hypot(velocity.dx, velocity.dy)), k = min(1, limit / speed)
        fly(from: from, velocity: CGVector(dx: velocity.dx * k, dy: velocity.dy * k), size: size)
    }

    private func advance(_ p: Projectile, _ dt: CGFloat) {
        let old = p.at
        p.life += dt
        p.velocity.dy -= FriendCrowd.gravity * dt
        p.at.x += p.velocity.dx * dt
        p.at.y += p.velocity.dy * dt
        // hit somebody?
        let candidates = p.target.map { [$0] } ?? (friends + peekers)
        for f in candidates where f !== p.thrower && !f.isBall {
            let c = chest(of: f)
            if abs(p.at.x - c.x) < 30 && abs(p.at.y - c.y) < 46 {
                f.hit(from: p.velocity.dx)
                finish(p, at: p.at)
                return
            }
        }
        // or the top of something, coming down
        if p.velocity.dy < 0, let l = ledges.filter({ $0.holds(p.at.x) && old.y >= $0.top && p.at.y <= $0.top }).max(by: { $0.top < $1.top }) {
            finish(p, at: CGPoint(x: p.at.x, y: l.top + 4))
            return
        }
        let screens = NSScreen.screens.map { $0.frame }
        if p.life > 4 || !screens.contains(where: { $0.insetBy(dx: -60, dy: -60).contains(p.at) || p.at.y > $0.maxY && p.at.x > $0.minX && p.at.x < $0.maxX }) {
            finish(p, at: nil)
            return
        }
        p.window.setFrameOrigin(NSPoint(x: p.at.x - p.window.frame.width / 2, y: p.at.y - p.window.frame.height / 2))
    }

    private func finish(_ p: Projectile, at point: CGPoint?) {
        p.end()
        projectiles.removeAll { $0 === p }
        if let point { onBurst?(point) }
    }

    // MARK: Snowball fight

    /// One friend throws at another, who throws back, a few times. Visitors step in if you have fewer than two.
    @discardableResult
    func snowFight(rounds: Int = 6, over: Bool = true) -> Bool {
        guard visible, !fighting, let screen = NSScreen.main ?? NSScreen.screens.first else { return false }
        var players = friends.filter { !$0.isBall && !$0.isHeld && !$0.isPeeking && $0.spec.kind != "gift" }.shuffled()
        players = Array(players.prefix(2))
        var guests: [Friend] = []
        while players.count < 2 {
            let f = Friend(spec: FriendSpec(kind: players.isEmpty ? "snowman" : theme.friend, hat: "bobble", neck: players.isEmpty ? "redscarf" : "stripes"))
            f.hook(self); f.redraw(theme: theme)
            let ground = screen.frame.minY - 2
            let taken = players.first?.foot.x
            let x: CGFloat
            if let taken { x = taken < screen.frame.midX ? taken + 320 : taken - 320 }
            else { x = screen.frame.midX - 180 }
            f.foot = CGPoint(x: x, y: ground)
            f.spotlight = true
            f.quiet = !over
            f.window.orderFrontRegardless()
            f.hop()
            peekers.append(f); guests.append(f); players.append(f)
        }
        fighting = true
        players.forEach { $0.quiet = !over; $0.spotlight = true }
        players[0].say("Snowball fight!", seconds: 1.4)
        for round in 0..<rounds {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + Double(round) * 1.25) { [weak self, weak a = players[round % 2], weak b = players[(round + 1) % 2]] in
                guard let self, fighting, let a, let b, visible else { return }
                lob(from: a, to: b)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + Double(rounds) * 1.25 + 1.2) { [weak self] in
            guard let self, fighting else { return }
            fighting = false
            for f in players where friends.contains(where: { $0 === f }) { f.quiet = false; f.spotlight = false; f.react(.jump, theme: theme) }
            for g in guests { remove(g) }
        }
        return true
    }

    private func lob(from a: Friend, to b: Friend) {
        a.throwing(towards: b.foot.x > a.foot.x)
        let start = CGPoint(x: a.foot.x + (b.foot.x > a.foot.x ? 30 : -30), y: a.foot.y + 62)
        let goal = chest(of: b)
        let t = max(0.55, min(1.1, abs(goal.x - start.x) / 520))
        let v = CGVector(dx: (goal.x - start.x) / t, dy: (goal.y - start.y) / t + FriendCrowd.gravity * t / 2)
        fly(from: start, velocity: v, size: 22, thrower: a, target: b)
    }

    // MARK: The yeti

    /// A yeti sneaks in and carries a snowman off. Click him in time and he runs away empty handed.
    /// What he takes always comes back a little later.
    @discardableResult
    func yetiRaid(hurry: Double = 1, over: Bool = true) -> Friend? {
        guard visible, raid == nil, let screen = NSScreen.main ?? NSScreen.screens.first else { return nil }
        let owned = friends.filter { !$0.isBall && !$0.isHeld && $0.spec.kind != "yeti" && $0.spec.kind != "gift" }
        let victim = owned.filter { $0.spec.kind == "snowman" }.randomElement() ?? owned.randomElement()
        let yeti = Friend(spec: FriendSpec(kind: "yeti"))
        yeti.hook(self); yeti.redraw(theme: theme)
        yeti.spotlight = true
        yeti.quiet = !over
        victim?.quiet = !over
        let target = victim?.foot ?? CGPoint(x: screen.frame.midX, y: screen.frame.minY - 2)
        let fromLeft = target.x < screen.frame.midX
        let outside = fromLeft ? screen.frame.minX - 90 : screen.frame.maxX + 90
        yeti.foot = CGPoint(x: outside, y: target.y)
        peekers.append(yeti)
        raid = yeti
        yeti.window.orderFrontRegardless()
        let beside = target.x + (fromLeft ? -62 : 62)
        yeti.walk(to: beside, speed: 190 * hurry) { [weak self, weak yeti, weak victim] in
            guard let self, let yeti, raid === yeti else { return }
            guard let victim, friends.contains(where: { $0 === victim }) else {
                yeti.say("No snowmen? Aww…", seconds: 1.6)
                later(2 / hurry, yeti) { [weak self] in self?.leave(yeti, to: outside, speed: 150 * hurry) }
                return
            }
            yeti.say("Ooh, a snowman!", seconds: 1.5)
            victim.say("Help!", seconds: 1.5)
            later(2.4 / hurry, yeti) { [weak self, weak victim] in
                guard let self, let victim, friends.contains(where: { $0 === victim }) else { return }
                yeti.say("Mine now!", seconds: 1.4)
                stolen = victim
                victim.isHeld = true
                yeti.carry = victim
                leave(yeti, to: outside, speed: 120 * hurry)
            }
        }
        return yeti
    }

    private func later(_ seconds: Double, _ yeti: Friend, _ work: @escaping () -> Void) {
        let act = yeti.act
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, weak yeti] in
            guard let self, let yeti, raid === yeti, yeti.act == act else { return }
            work()
        }
    }

    private func leave(_ yeti: Friend, to x: CGFloat, speed: Double) {
        yeti.walk(to: x, speed: speed) { [weak self, weak yeti] in
            guard let self, let yeti else { return }
            yeti.carry = nil
            raid = nil
            remove(yeti)
            if let gone = stolen {                       // it escapes and comes back
                stolen = nil
                gone.window.orderOut(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self, weak gone] in
                    guard let self, let gone, friends.contains(where: { $0 === gone }) else { return }
                    comeBack(gone, say: "I escaped!")
                }
            }
        }
    }

    /// The yeti was clicked: he lets go and runs.
    func shoo(_ yeti: Friend) {
        guard raid === yeti else { return }
        yeti.act += 1
        yeti.stopMoving()
        yeti.carry = nil
        yeti.say("Eek!", seconds: 1.0)
        yeti.hop()
        if let freed = stolen {
            stolen = nil
            freed.isHeld = false; freed.quiet = false
            freed.say("Thank you!", seconds: 1.6)
            drop(freed)
        }
        let screen = yeti.window.screen ?? NSScreen.screens[0]
        let x = yeti.foot.x < screen.frame.midX ? screen.frame.minX - 90 : screen.frame.maxX + 90
        leave(yeti, to: x, speed: 520)
    }

    // MARK: Presents

    /// A present falls from the sky. Click it to open it.
    @discardableResult
    func dropPresent(at point: CGPoint, over: Bool = true) -> Friend? {
        guard friends.filter({ $0.spec.kind == "gift" }).count < 3, let f = add(FriendSpec(kind: "gift"), at: point) else { return nil }
        f.spotlight = true
        f.quiet = !over
        drop(f)
        f.say("Open me!", seconds: 2.4)
        return f
    }

    /// Inside is a new friend, or a new outfit if the screen is already full.
    func open(_ present: Friend) {
        let at = present.foot
        remove(present)
        var spec = FriendSpec(kind: FriendArt.kinds.randomElement()!.id)
        spec.hat = FriendArt.hats.dropFirst().randomElement()!.id
        spec.clothes = FriendArt.outfits.randomElement()!.id
        spec.held = FriendArt.helds.randomElement()!.id
        if spec.kind == "tree" { spec.decor = ["star", "baubles", "lights"] }
        if let f = add(spec, at: at) {
            f.react(.love, theme: theme)
            f.say("Surprise!", seconds: 2)
            drop(f)
        } else if let f = friends.filter({ !$0.isBall }).randomElement() {
            f.spec.hat = spec.hat; f.spec.clothes = spec.clothes
            f.redraw(theme: theme)
            f.react(.love, theme: theme)
        }
        onBurst?(CGPoint(x: at.x, y: at.y + 30))
        onChange?()
    }
}
