// Weather.swift: everything that falls, flies or settles on one screen.
// One list of particles is moved (Motion.swift) and drawn (Renderer.swift) every time the screen refreshes:
//   - the steady weather, near and far
//   - flakes settling softly into the piles
//   - piles that slide off moved windows bit by bit, tumble, bounce and burst into powder
//   - the wake of the pointer, and snowballs growing as you roll them
// Used by: Overlay.swift, App.swift.
import AppKit
import QuartzCore
import simd

final class Motes {
    static let maxAll = 1500
    var all: [Particle] = []
    var air = Air()
    var atlas: Atlas?
    var link: CADisplayLink?
    var last: TimeInterval = 0
    var frame: TimeInterval = 0          // when the last picture was made
    var due: Float = 0
    var dueNear: Float = 0
    var intervals: [Double] = []         // the latest gaps between pictures, for the smoothness test
    var rolling: [Int: CALayer] = [:]
    static var slow: Double = 1          // 0.25 in "slow motion", to judge the movement
}

/// CADisplayLink needs an object with a method; this one does not keep the overlay alive.
private final class Ticker: NSObject {
    weak var overlay: Overlay?
    init(_ o: Overlay) { overlay = o }
    @objc func tick(_ link: CADisplayLink) {
        guard let overlay else { link.invalidate(); return }
        overlay.frame(at: link.targetTimestamp)
    }
}

extension Overlay {
    var moteCount: Int { motes.all.count }
    private var landing: Bool { settings.piles && (theme.pile == .soft || theme.pile == .litter || theme.pile == .water) }
    private var behind: Bool { placement == "behind" }
    private var nearNames: [String] {
        if theme.pile == .water && theme.id == "rain" { return ["rain"] }
        return theme.litter.isEmpty ? ["flakeSoft", "flakeSoft", "flakeStar"] : theme.litter
    }
    private var lumpName: String { theme.pile == .soft && theme.litter.isEmpty ? "lump" : theme.litter.randomElement() ?? "drop" }

    // MARK: Start, stop, reset

    /// Makes the picture sheet for the scene and fills the sky, so nothing starts from an empty screen.
    func resetWeather() {
        let names = theme.flakes.map { $0.image } + theme.litter + ["flakeSoft", "flakeStar", "lump", "drop", "spark"]
        motes.atlas = Atlas(names)
        motes.all.removeAll(keepingCapacity: true)
        motes.air.wind = Float(settings.wind)
        if settings.falling {
            for (i, f) in theme.flakes.enumerated() {
                for _ in 0..<population(f) where motes.all.count < Motes.maxAll { motes.all.append(ambient(i, anywhere: true)) }
            }
        }
        render()
        manageMotes()
    }

    /// How many of one kind belong on this screen.
    private func population(_ f: Flake) -> Int {
        let W = Float(screen.frame.width), H = Float(screen.frame.height)
        let amount = Float(settings.amount) * eco * W / 1500
        let stay: Float = theme.motion == .drift ? 14 : (H + 80) / max(14, Float(f.speed * settings.speed) * 0.8)
        let streaks = theme.motion == .drift && f.speed > 100
        return Int((f.rate * amount * (streaks ? 1.2 : min(stay, 26))).rounded())
    }

    private func ambient(_ index: Int, anywhere: Bool) -> Particle {
        let f = theme.flakes[index]
        let area = screen.frame
        let manner = Manner.of(f.image)
        // leaves, petals and rain stay readable: they are never as far away as the faintest snow
        let solid = manner != .snow && manner != .twinkle
        let depth = Float.random(in: solid ? 0.6...1 : 0.25...1) * Float(0.55 + 0.45 * min(1, f.scale))
        let rises = theme.motion == .rise, drifts = theme.motion == .drift
        var y: Float
        if anywhere || drifts { y = .random(in: Float(area.minY)...Float(area.maxY)) }
        else { y = rises ? Float(area.minY) - 25 : Float(area.maxY) + .random(in: 5...60) }
        let margin = Float(area.width) * 0.12
        let streak = drifts && f.speed > 100
        var fall = Float(f.speed * settings.speed) * (0.45 + 0.75 * depth)
        if rises || manner == .ember { fall = -fall }
        if streak { fall = 190 }
        let cell = motes.atlas?.cell(f.image) ?? 0
        var p = Particle(at: SIMD2(.random(in: Float(area.minX) - margin...Float(area.maxX) + margin), y), manner: manner,
                         cell: cell, size: Float(f.scale * settings.size) * (0.45 + 0.75 * depth) * (manner == .rain ? 1.45 : solid ? 1.2 : 1), depth: depth,
                         alpha: min(1, f.alpha * (manner == .rain ? 1.55 : solid ? 1.15 : 1)) * (solid ? 0.65 + 0.35 * depth : 0.4 + 0.6 * depth), fall: fall, phase: .random(in: 0...6.28), rate: .random(in: 0.9...2.4),
                         front: !behind, lands: !behind && depth > 0.6 && !rises && !drifts)
        p.spin = Float(f.spin) * .random(in: -1...1)
        p.flip = .random(in: 0...6.28)
        p.velocity = SIMD2(motes.air.wind * 40, -fall)
        p.carries = manner == .rain ? 0.3 : 0.8
        p.ambient = true
        p.origin = -(index + 10)          // which kind it is, so the same kind can replace it
        return p
    }

    // MARK: The steady beat

    /// Runs while there is something to move and the sheets can be seen.
    func manageMotes() {
        let seen = window.occlusionState.contains(.visible) || ledgeWindow.occlusionState.contains(.visible)
        let wanted = seen && (!motes.all.isEmpty || settings.falling && (!theme.flakes.isEmpty) || !easingDone)
        if wanted && motes.link == nil, let view = window.contentView {
            let link = view.displayLink(target: makeTicker(), selector: #selector(Ticker.tick(_:)))
            motes.last = 0
            link.add(to: .main, forMode: .common)
            motes.link = link
        }
        if let link = motes.link {
            let top: Float = eco < 1 ? 30 : 60
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: top, preferred: top)
            link.isPaused = !wanted
            if !wanted { motes.last = 0 }
        }
    }
    private func makeTicker() -> NSObject { Ticker(self) }

    func stopMotes() { motes.link?.invalidate(); motes.link = nil; motes.last = 0 }

    func clearMotes() {
        motes.all.removeAll()
        motes.rolling.values.forEach { $0.removeFromSuperlayer() }
        motes.rolling = [:]
        render()
    }

    var animating: Bool { motes.link?.isPaused == false && CACurrentMediaTime() - motes.frame < 0.25 }

    func frame(at time: TimeInterval) {
        let gap = motes.last > 0 ? time - motes.last : 1.0 / 60
        if motes.last > 0 { motes.intervals.append(gap); if motes.intervals.count > 600 { motes.intervals.removeFirst(100) } }
        motes.last = time
        motes.frame = CACurrentMediaTime()
        step(CGFloat(min(0.05, max(0.001, gap)) * Motes.slow))
        render()
    }

    // MARK: One moment

    /// Moves everything on by `dt` seconds. Also used directly by the tests.
    func step(_ dt: CGFloat) {
        let t = Float(dt)
        motes.air.wind = Float(settings.wind)
        motes.air.advance(t)
        slide(dt)
        breed(t)
        let area = screen.frame
        let ledges = piles.map { ($0.key, $0.value) }
        let highest = ledges.reduce(area.minY) { max($0, $1.1.ledge.top + 60) }
        var touched = false
        var born: [Particle] = []
        var i = 0
        while i < motes.all.count {
            var p = motes.all[i]
            var gone = false
            if p.delay > 0 {
                p.delay -= t
            } else if p.settling > 0 {
                // touching down: slows, sinks a little and fades while the pile takes it in
                p.settling -= t
                p.velocity *= exp(-t * 9)
                p.at += p.velocity * t
                p.alpha *= exp(-t * 6)
                p.size *= exp(-t * 1.5)
                gone = p.settling <= 0
            } else {
                let old = p.at
                p.advance(t, air: motes.air)
                let x = CGFloat(p.at.x), y = CGFloat(p.at.y)
                if p.lands && p.velocity.y < 0 && y < highest {
                    var best: (Overlay.Pile, CGFloat)?
                    for (id, pile) in ledges where pile.ledge.holds(x) {
                        if id == p.origin && p.age < 0.7 { continue }
                        let surface = pile.ledge.top + modelHeight(pile, atScreenX: x)
                        if CGFloat(old.y) >= surface - 1 && y <= surface && surface > (best?.1 ?? -.infinity) { best = (pile, surface) }
                    }
                    if let (pile, surface) = best {
                        touched = true
                        p.at.y = Float(surface)
                        if p.manner == .chunk && !p.bounced && p.velocity.y < -230 {
                            // a lump bounces once and throws up powder
                            p.bounced = true; p.origin = Int.min
                            p.velocity = SIMD2(p.velocity.x * 0.5 + .random(in: -30...30), -p.velocity.y * 0.24)
                            p.size *= 0.65; p.carries *= 0.5
                            if settings.piles { pile.model.deposit(at: x - pile.ledge.rect.minX, amount: CGFloat(p.carries), radius: CGFloat(p.spread)) }
                            born += powder(at: p.at, count: 4)
                        } else {
                            if settings.piles { pile.model.deposit(at: x - pile.ledge.rect.minX, amount: CGFloat(p.carries), radius: CGFloat(p.spread)) }
                            if p.manner == .rain { born += splash(at: p.at); gone = true }
                            else if p.manner == .droplet { gone = true }
                            else {
                                if p.manner == .chunk { born += powder(at: p.at, count: 3) }
                                p.settling = p.manner == .chunk ? 0.18 : 0.45
                                p.velocity = SIMD2(p.velocity.x * 0.25, -6)
                            }
                        }
                    }
                }
                let margin: Float = Float(area.width) * 0.15
                if y < area.minY - 40 && p.velocity.y <= 0 || y > area.maxY + 90 && (p.velocity.y >= 0 || !p.ambient)
                    || p.at.x < Float(area.minX) - margin || p.at.x > Float(area.maxX) + margin || p.age > 70 { gone = true }
                if p.manner == .droplet && p.age > 0.5 || !p.ambient && p.manner == .snow && p.age > 11 { gone = true }
                if theme.motion == .drift && p.ambient && p.age > 18 { gone = true }
                if p.manner == .bubble && p.ambient && p.age > 3 && Float.random(in: 0...1) < t * 0.035 {     // pop
                    born += powder(at: p.at, count: 5, name: "spark"); gone = true
                }
            }
            if gone {
                // the steady weather replaces what leaves
                if p.ambient && settings.falling, case let kind = -p.origin - 10, kind >= 0, kind < theme.flakes.count {
                    motes.all[i] = ambient(kind, anywhere: false)
                    i += 1
                    continue
                }
                motes.all.swapAt(i, motes.all.count - 1)
                motes.all.removeLast()
                continue
            }
            motes.all[i] = p
            i += 1
        }
        for p in born where motes.all.count < Motes.maxAll { motes.all.append(p) }
        ease(dt)
        if touched && !animating { syncPiles() }
    }

    /// Flakes that start a little above the ledges and come down on them. Behind your windows these are the
    /// only ones in front, so they stay off your work.
    private func breed(_ dt: Float) {
        guard landing, settings.falling, behind, let kind = theme.flakes.first else { return }
        var spots: [(span: Span, ledge: Ledge)] = []
        for pile in piles.values where !pile.ledge.isFloor { for s in pile.ledge.spans { spots.append((s, pile.ledge)) } }
        for pile in piles.values where pile.ledge.isFloor { for s in pile.ledge.spans { spots.append((s, pile.ledge)) } }
        let width = spots.reduce(0) { $0 + $1.span.width }
        guard width > 0 else { return }
        motes.dueNear += dt * Float(min(30, width / 80)) * Float(settings.amount) * eco
        let rain = theme.id == "rain"
        while motes.dueNear >= 1 {
            motes.dueNear -= 1
            guard motes.all.count < Motes.maxAll else { break }
            var pick = CGFloat.random(in: 0..<width)
            guard let spot = spots.first(where: { pick -= $0.span.width; return pick < 0 }) else { continue }
            let floor = spot.ledge.isFloor
            let y = min(screen.frame.maxY - 4, spot.ledge.top + .random(in: 60...(floor ? 300 : 150)))
            let name = nearNames.randomElement()!
            let fall = (rain ? 560 : min(70, Float(kind.speed))) * Float(settings.speed) * .random(in: 0.75...1.15)
            var p = Particle(at: SIMD2(Float(CGFloat.random(in: spot.span.lo...spot.span.hi)), Float(y)), manner: Manner.of(name),
                             cell: motes.atlas?.cell(name) ?? 0, size: Float(settings.size) * (theme.litter.isEmpty ? .random(in: 0.45...0.8) : .random(in: 0.45...0.65)),
                             depth: 0.75, alpha: 0.95, fall: fall, phase: .random(in: 0...6.28), rate: .random(in: 1...2.4),
                             front: !floor, lands: true)
            p.velocity = SIMD2(motes.air.wind * 30, -fall)
            p.spin = p.manner == .snow ? .random(in: -0.8...0.8) : .random(in: -2...2)
            p.carries = rain ? 0.4 : 1.3
            p.ambient = false
            motes.all.append(p)
        }
    }

    private func powder(at point: SIMD2<Float>, count: Int, name: String = "flakeSoft") -> [Particle] {
        (0..<count).map { _ in
            var p = Particle(at: point + SIMD2(.random(in: -5...5), .random(in: 2...6)), manner: name == "spark" ? .twinkle : .droplet,
                             cell: motes.atlas?.cell(name) ?? 0, size: .random(in: 0.25...0.55), depth: 1, alpha: 0.85, fall: 20,
                             phase: .random(in: 0...6.28), rate: 6, front: true, lands: false)
            p.velocity = SIMD2(.random(in: -75...75), .random(in: 30...130))
            p.ambient = false
            if p.manner == .twinkle { p.fall = 40 }
            return p
        }
    }

    private func splash(at point: SIMD2<Float>) -> [Particle] {
        guard Float.random(in: 0...1) < 0.55 else { return [] }
        return powder(at: point, count: 2, name: "drop").map { var p = $0; p.size = 0.4; p.age = 0.2; return p }
    }

    /// A speck left behind a flying snowball.
    func trail(at point: CGPoint) {
        guard screen.frame.contains(point), motes.all.count < Motes.maxAll else { return }
        var p = powder(at: SIMD2(Float(point.x), Float(point.y)), count: 1)[0]
        p.velocity *= 0.2; p.size = .random(in: 0.2...0.4)
        motes.all.append(p)
    }

    // MARK: Piles sliding off

    /// A lump that leaves a pile.
    func throwLump(at point: CGPoint, velocity: CGVector, snow: CGFloat, origin: Int, delay: Float = 0) {
        guard motes.all.count < Motes.maxAll else { return }
        let name = lumpName, manner: Manner = name == "lump" || name == "drop" ? .chunk : Manner.of(name)
        var p = Particle(at: SIMD2(Float(point.x), Float(point.y)), manner: manner, cell: motes.atlas?.cell(name) ?? 0,
                         size: name == "lump" ? Float(min(1.7, 0.4 + snow / 8)) * .random(in: 0.7...1.2) : .random(in: 0.5...0.8),
                         depth: 1, alpha: 1, fall: manner == .chunk ? 0 : 90, phase: .random(in: 0...6.28), rate: .random(in: 1.5...3),
                         front: true, lands: true)
        p.velocity = SIMD2(Float(velocity.dx), Float(velocity.dy))
        p.spin = .random(in: -5...5)
        p.carries = Float(snow)
        p.spread = 14
        p.origin = origin
        p.delay = delay
        p.ambient = false
        motes.all.append(p)
    }

    private var sheds: Bool { settings.piles && (theme.pile == .soft || theme.pile == .litter || theme.pile == .water) }

    /// A window moved fast: its snow does not come along. It lets go from the trailing end, bit by bit.
    func startSlide(_ p: Overlay.Pile, movedBy dx: CGFloat, dy: CGFloat) {
        guard sheds, p.model.peak > 2 else { return }
        let drift = max(-170, min(170, -dx * 1.3))
        if p.slide != nil { p.slide!.drift = drift; return }
        let toRight = dx < 0                                  // the window goes left, so the right end trails
        p.slide = Slide(done: 0, fromRight: toRight, drift: drift, lift: dy < 0 ? 90 : 20)
    }

    private func slide(_ dt: CGFloat) {
        var changed = false
        for p in piles.values {
            guard var s = p.slide else { continue }
            let width = p.ledge.rect.width
            let next = min(width + 8, s.done + max(10, width / 0.42 * dt))
            var x = s.done
            while x < next {
                let local = s.fromRight ? width - x : x
                let h = p.model.take(from: local - 6.5, to: local + 6.5)
                if h > 1.2 {
                    throwLump(at: CGPoint(x: p.ledge.rect.minX + local, y: p.ledge.top + h * .random(in: 0.35...0.9)),
                              velocity: CGVector(dx: s.drift * .random(in: 0.5...1.1) + .random(in: -25...25), dy: .random(in: -10...s.lift)),
                              snow: h * 0.6, origin: p.ledge.id)
                }
                x += 13
            }
            s.done = x
            p.slide = s.done >= width ? nil : s
            changed = true
        }
        if changed { showLedgeSheet(); if !animating { syncPiles() } }
    }

    /// Drops the whole pile at once, each lump a moment after its neighbour (a closed or minimised window).
    func shed(_ p: Overlay.Pile, drift: CGFloat) {
        guard sheds, p.model.peak > 2 else { return }
        for s in p.ledge.spans {
            var x = s.lo + 5
            while x < s.hi {
                let h = modelHeight(p, atScreenX: x)
                if h > 1.5 {
                    throwLump(at: CGPoint(x: x, y: p.ledge.top + h * .random(in: 0.3...1)),
                              velocity: CGVector(dx: drift + .random(in: -35...35), dy: .random(in: -10...80)),
                              snow: h * 0.55, origin: p.ledge.id, delay: Float.random(in: 0...0.28))
                }
                x += 13
            }
        }
        showLedgeSheet()
        manageMotes()
    }

    /// A pile that has grown too deep now and then lets a small avalanche go over one end.
    func sag(_ p: Overlay.Pile) {
        guard sheds, theme.pile == .soft, !p.ledge.isFloor, p.slide == nil, p.model.peak > p.model.maxDepth * 1.12,
              let s = p.ledge.spans.randomElement() else { return }
        let atRight = Bool.random()
        for k in 0..<4 {
            let x = atRight ? s.hi - 6 - CGFloat(k) * 9 : s.lo + 6 + CGFloat(k) * 9
            let local = x - p.ledge.rect.minX
            let h = p.model.heights[max(0, min(p.model.heights.count - 1, Int(local / PileModel.step)))]
            p.model.carve(at: local, radius: 9)
            if h > 2 {
                throwLump(at: CGPoint(x: x, y: p.ledge.top + h * 0.6), velocity: CGVector(dx: atRight ? 40 : -40, dy: 15),
                          snow: h * 0.4, origin: p.ledge.id, delay: Float(k) * 0.09)
            }
        }
    }

    // MARK: The pointer

    /// The pointer moved: it stirs the air, sweeps snow off a pile when fast, and rolls a ball when slow.
    func brush(at point: CGPoint, velocity: CGVector) {
        guard screen.frame.contains(point) else { return }
        let speed = hypot(velocity.dx, velocity.dy)
        guard speed > 25 else { return }
        motes.air.stir(at: SIMD2(Float(point.x), Float(point.y)), velocity: SIMD2(Float(velocity.dx), Float(velocity.dy)))
        guard sheds else { return }
        for p in piles.values where p.ledge.holds(point.x) {
            let h = modelHeight(p, atScreenX: point.x)
            guard h > 2.5, point.y >= p.ledge.top - 4, point.y <= p.ledge.top + h + 8 else { continue }
            if speed < 230 {
                guard h > 6 else { continue }
                swept[p.ledge.id, default: 0] += abs(velocity.dx) * 0.045
                p.model.carve(at: point.x - p.ledge.rect.minX, radius: 11)
                roll(p, at: point.x, travelled: swept[p.ledge.id, default: 0])
                if !animating { syncPiles() }
                continue
            }
            p.model.carve(at: point.x - p.ledge.rect.minX, radius: 20)
            for _ in 0..<min(7, 3 + Int(h / 5)) {
                throwLump(at: CGPoint(x: point.x + .random(in: -12...12), y: p.ledge.top + h * .random(in: 0.5...1) + 2),
                          velocity: CGVector(dx: max(-280, min(280, velocity.dx * 0.34)) + .random(in: -45...45), dy: .random(in: 60...200)),
                          snow: h * 0.18, origin: p.ledge.id)
            }
            for q in powder(at: SIMD2(Float(point.x), Float(p.ledge.top + h)), count: 5) { motes.all.append(q) }
            if !animating { syncPiles() }
            showLedgeSheet()
            manageMotes()
        }
    }

    /// The snowball you are rolling grows under the pointer; far enough, and it is yours to pick up.
    private func roll(_ p: Overlay.Pile, at x: CGFloat, travelled: CGFloat) {
        let id = p.ledge.id
        let size = 5 + min(1, travelled / 150) * 17
        let ball = motes.rolling[id] ?? {
            let l = CALayer()
            l.contents = Art.image(theme.litter.first ?? "lump")
            pileRoot.addSublayer(l)
            motes.rolling[id] = l
            return l
        }()
        let at = local(CGPoint(x: x, y: p.ledge.top + modelHeight(p, atScreenX: x) + size / 2))
        still {
            ball.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            ball.position = at
            ball.setAffineTransform(CGAffineTransform(rotationAngle: -travelled / 9))
        }
        showLedgeSheet()
        let mine = travelled
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in      // left alone, it crumbles away
            guard let self, swept[id] == mine, motes.rolling[id] === ball else { return }
            ball.removeFromSuperlayer(); motes.rolling[id] = nil; swept[id] = 0
        }
        if travelled > 150 {
            swept[id] = 0
            ball.removeFromSuperlayer(); motes.rolling[id] = nil
            onRolled?(CGPoint(x: x, y: p.ledge.top + modelHeight(p, atScreenX: x) + 8))
        }
    }

    // MARK: Drawing

    func render() {
        guard let atlas = motes.atlas else { return }
        let (back, near) = instances(atlas)
        skySheet.draw(back, atlas: atlas)
        frontSheet.draw(near, atlas: atlas)
    }

    /// Everything in the air, as pictures to draw: behind the windows, and in front.
    func instances(_ atlas: Atlas) -> (back: [Instance], near: [Instance]) {
        var back: [Instance] = [], near: [Instance] = []
        back.reserveCapacity(motes.all.count)
        let origin = SIMD2<Float>(Float(screen.frame.minX), Float(screen.frame.minY))
        for p in motes.all where p.delay <= 0 {
            let look = p.look()
            let side = atlas.side(p.cell) * p.size / 2
            let appear = p.ambient ? 1 : min(1, p.age * 3.5 + (p.manner == .chunk || p.manner == .droplet ? 1 : 0))
            let i = Instance(center: p.at - origin, half: SIMD2(side * look.wide, side * look.tall),
                             turn: p.angle,
                             alpha: max(0, min(1, look.alpha)) * appear,
                             shade: look.shade, cell: Float(p.cell))
            if p.front && behind { near.append(i) } else { back.append(i) }
        }
        return (back, near)
    }

    /// The weather as one picture of the whole screen (for the tests).
    func weatherPicture() -> CGImage? {
        guard let atlas = motes.atlas else { return nil }
        let (back, near) = instances(atlas)
        return Surface.picture(back + near, atlas: atlas, size: screen.frame.size)
    }
}
