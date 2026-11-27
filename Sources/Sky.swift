// Sky.swift: the special moments overhead: Santa's sleigh, lightning on rainy days, meteors on starry
// nights, fireflies that gather round a resting pointer, and the burst of a snowball.
// All of it is Core Animation, so it costs this app next to nothing. Used by: App.swift, Play.swift (bursts).
import AppKit
import QuartzCore

extension Overlay {
    private func sprite(_ name: String, at p: CGPoint, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CALayer {
        let img = Art.image(name)
        let l = CALayer()
        l.contents = img
        l.bounds = CGRect(x: 0, y: 0, width: CGFloat(img.width) / 2, height: CGFloat(img.height) / 2)
        l.anchorPoint = anchor
        l.position = p
        return l
    }

    /// A shower of specks from one point.
    private func spray(_ name: String, at point: CGPoint, count: Int, speed: CGFloat, gravity: CGFloat, life: Float, scale: CGFloat, into parent: CALayer) {
        let e = CAEmitterLayer()
        e.emitterPosition = point
        let c = CAEmitterCell()
        c.contents = Art.image(name); c.contentsScale = 2
        c.birthRate = Float(count) * 10; c.lifetime = life; c.velocity = speed; c.velocityRange = speed * 0.6
        c.emissionRange = .pi * 2; c.yAcceleration = -gravity
        c.scale = scale; c.scaleRange = scale * 0.5; c.alphaSpeed = -1 / life; c.spinRange = 4
        e.emitterCells = [c]
        e.beginTime = CACurrentMediaTime()
        parent.addSublayer(e)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { e.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(life) + 0.3) { [weak self] in e.removeFromSuperlayer(); self?.showLedgeSheet() }
    }

    /// A snowball breaking.
    func burst(at screenPoint: CGPoint) {
        guard screen.frame.contains(screenPoint) else { return }
        let name = theme.litter.first ?? (theme.pile == .water ? "drop" : "lump")
        spray(name, at: local(screenPoint), count: 14, speed: 130, gravity: 420, life: 0.8, scale: 0.55, into: pileRoot)
        showLedgeSheet()
        if let p = piles.values.first(where: { $0.ledge.holds(screenPoint.x) && abs($0.ledge.top - screenPoint.y) < 12 }), settings.piles {
            p.model.deposit(at: screenPoint.x - p.ledge.rect.minX, amount: 5, radius: 18)
            still { redraw(p) }
        }
    }

    // MARK: Santa

    /// The sleigh and two reindeer gallop across the sky; half way, `drop` is told where a present falls from.
    func sendSanta(over: Bool, drop: @escaping (CGPoint) -> Void) {
        guard santaLayer == nil else { return }
        let team = CALayer()
        team.bounds = CGRect(x: 0, y: 0, width: 250, height: 100)
        team.addSublayer(sprite("santa", at: CGPoint(x: 52, y: 48)))
        for (i, x) in [CGFloat(140), 205].enumerated() {
            let deer = CALayer()
            deer.position = CGPoint(x: x, y: 44)
            for (k, lx) in [CGFloat(-17), -9, 6, 13].enumerated() {
                let leg = sprite("deerLeg", at: CGPoint(x: lx, y: -10), anchor: CGPoint(x: 0.5, y: 0.92))
                let run = CABasicAnimation(keyPath: "transform.rotation.z")
                run.fromValue = k < 2 ? -0.75 : 0.75; run.toValue = k < 2 ? 0.35 : -0.35
                run.duration = 0.24; run.autoreverses = true; run.repeatCount = .infinity
                run.timeOffset = Double(k % 2) * 0.07 + Double(i) * 0.1
                leg.add(run, forKey: "run")
                deer.addSublayer(leg)
            }
            deer.addSublayer(sprite("deer", at: CGPoint(x: 2, y: 4)))
            let bound = CABasicAnimation(keyPath: "position.y")
            bound.fromValue = 41; bound.toValue = 50; bound.duration = 0.48; bound.autoreverses = true; bound.repeatCount = .infinity
            bound.timeOffset = Double(i) * 0.22
            bound.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            deer.add(bound, forKey: "bound")
            team.addSublayer(deer)
        }
        let reins = CAShapeLayer()
        let path = CGMutablePath(); path.move(to: CGPoint(x: 90, y: 40)); path.addQuadCurve(to: CGPoint(x: 140, y: 44), control: CGPoint(x: 115, y: 30)); path.addLine(to: CGPoint(x: 205, y: 46))
        reins.path = path; reins.strokeColor = NSColor(hex: 0xD9A94A).cgColor; reins.fillColor = nil; reins.lineWidth = 1.2
        team.insertSublayer(reins, at: 0)
        let trail = CAEmitterLayer()
        trail.emitterPosition = CGPoint(x: 14, y: 22)
        let c = CAEmitterCell()
        c.contents = Art.image("star"); c.contentsScale = 2; c.birthRate = 14; c.lifetime = 1.6; c.velocity = 24; c.velocityRange = 16
        c.emissionRange = .pi * 2; c.yAcceleration = -30; c.scale = 0.5; c.scaleRange = 0.3; c.alphaSpeed = -0.6; c.spinRange = 3
        trail.emitterCells = [c]
        team.addSublayer(trail)

        let W = screen.frame.width, y = screen.frame.height * 0.78, seconds = Double((W + 400) / 170)
        let fly = CAKeyframeAnimation(keyPath: "position")
        let course = CGMutablePath()
        course.move(to: CGPoint(x: -140, y: y - 40))
        course.addCurve(to: CGPoint(x: W + 200, y: y + 20), control1: CGPoint(x: W * 0.3, y: y + 90), control2: CGPoint(x: W * 0.65, y: y - 110))
        fly.path = course; fly.duration = seconds; fly.calculationMode = .paced; fly.fillMode = .forwards; fly.isRemovedOnCompletion = false
        fly.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.75, 0.9)
        let parent = over ? pileRoot : visitorRoot
        still { team.position = CGPoint(x: -200, y: y); parent.addSublayer(team) }
        team.add(fly, forKey: "fly")
        santaLayer = team
        showLedgeSheet()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds * Double.random(in: 0.35...0.6)) { [weak self, weak team] in
            guard let self, let team, santaLayer === team else { return }
            let at = team.presentation()?.position ?? CGPoint(x: W / 2, y: y)
            drop(CGPoint(x: min(max(at.x - 80, 80), W - 80) + screen.frame.minX, y: at.y - 40 + screen.frame.minY))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, weak team] in
            team?.removeFromSuperlayer()
            if self?.santaLayer === team { self?.santaLayer = nil }
            self?.showLedgeSheet()
        }
    }

    // MARK: Lightning and meteors

    /// Called now and then: a soft flash on rainy days, a bursting meteor on starry nights.
    func ambient() {
        guard settings.falling, settings.glow else { return }
        if theme.id == "rain" { lightning() } else if theme.id == "space" { meteor() }
    }

    func lightning() {
        let W = screen.frame.width, H = screen.frame.height
        let flash = CALayer()
        flash.frame = CGRect(x: 0, y: 0, width: W, height: H)
        flash.backgroundColor = NSColor(hex: 0xCFE0FF).cgColor
        flash.opacity = 0
        let bolt = CAShapeLayer()
        let path = CGMutablePath()
        var p = CGPoint(x: .random(in: W * 0.15...W * 0.85), y: H - 30)
        path.move(to: p)
        while p.y > H * 0.55 { p = CGPoint(x: p.x + .random(in: -34...34), y: p.y - .random(in: 22...52)); path.addLine(to: p) }
        bolt.path = path; bolt.strokeColor = NSColor.white.cgColor; bolt.fillColor = nil; bolt.lineWidth = 2.4; bolt.lineJoin = .round
        bolt.shadowColor = NSColor(hex: 0x9FC0FF).cgColor; bolt.shadowOpacity = 1; bolt.shadowRadius = 9; bolt.shadowOffset = .zero
        bolt.opacity = 0
        for (layer, peak) in [(flash, Float(0.13)), (bolt, 0.95)] {      // gentle on the eyes: one soft double blink
            let a = CAKeyframeAnimation(keyPath: "opacity")
            a.values = [0, peak, peak * 0.2, peak * 0.7, 0]; a.keyTimes = [0, 0.1, 0.3, 0.45, 1]; a.duration = 0.8
            skyRoot.addSublayer(layer)
            layer.add(a, forKey: "flash")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { layer.removeFromSuperlayer() }
        }
    }

    func meteor() {
        let W = screen.frame.width, H = screen.frame.height
        let start = CGPoint(x: .random(in: W * 0.35...W * 0.95), y: H - 40)
        let end = CGPoint(x: start.x - .random(in: 180...380), y: start.y - .random(in: 170...330))
        let head = sprite("star", at: end)
        let tail = CAGradientLayer()
        tail.bounds = CGRect(x: 0, y: 0, width: 110, height: 3)
        tail.anchorPoint = CGPoint(x: 0, y: 0.5)
        tail.startPoint = CGPoint(x: 0, y: 0.5); tail.endPoint = CGPoint(x: 1, y: 0.5)
        tail.colors = [NSColor(hex: 0xFFF6C8).cgColor, NSColor(hex: 0xFFF6C8, alpha: 0).cgColor]
        tail.setAffineTransform(CGAffineTransform(rotationAngle: atan2(start.y - end.y, start.x - end.x)))
        tail.position = end
        for l in [tail, head] as [CALayer] {
            skyRoot.addSublayer(l)
            let a = CABasicAnimation(keyPath: "position")
            a.fromValue = start; a.toValue = end; a.duration = 0.7; a.timingFunction = CAMediaTimingFunction(name: .easeIn)
            l.add(a, forKey: "streak")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            tail.removeFromSuperlayer(); head.removeFromSuperlayer()
            guard let self else { return }
            spray("star", at: end, count: 18, speed: 110, gravity: 60, life: 1.1, scale: 0.55, into: skyRoot)
            spray("spark", at: end, count: 22, speed: 70, gravity: 40, life: 1.3, scale: 0.8, into: skyRoot)
        }
    }

    // MARK: Fireflies come to a resting pointer

    func gatherFireflies(at screenPoint: CGPoint) {
        guard theme.id == "fireflies", settings.falling, gathered == nil, screen.frame.contains(screenPoint) else { return }
        let group = CALayer()
        group.position = local(screenPoint)
        for i in 0..<14 {
            let l = sprite("firefly", at: .zero)
            l.setAffineTransform(CGAffineTransform(scaleX: 0.55, y: 0.55))
            let r = CGFloat.random(in: 16...62), a0 = CGFloat(i) / 14 * 2 * .pi
            let orbit = CAKeyframeAnimation(keyPath: "position")
            let ring = CGMutablePath()
            ring.addEllipse(in: CGRect(x: -r, y: -r * 0.7, width: 2 * r, height: 1.4 * r), transform: CGAffineTransform(rotationAngle: a0))
            orbit.path = ring; orbit.duration = Double.random(in: 2.4...5); orbit.repeatCount = .infinity; orbit.calculationMode = .paced
            orbit.timeOffset = Double.random(in: 0...3)
            let arrive = CABasicAnimation(keyPath: "opacity")
            arrive.fromValue = 0; arrive.toValue = 1; arrive.duration = 1.2
            l.add(orbit, forKey: "orbit"); l.add(arrive, forKey: "arrive")
            group.addSublayer(l)
        }
        still { skyRoot.addSublayer(group) }
        gathered = group
    }

    func scatterFireflies() {
        guard let g = gathered else { return }
        gathered = nil
        let leave = CABasicAnimation(keyPath: "transform.scale")
        leave.fromValue = 1; leave.toValue = 3
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 1; fade.toValue = 0
        let both = CAAnimationGroup(); both.animations = [leave, fade]; both.duration = 0.6; both.fillMode = .forwards; both.isRemovedOnCompletion = false
        g.add(both, forKey: "leave")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { g.removeFromSuperlayer() }
    }
}
