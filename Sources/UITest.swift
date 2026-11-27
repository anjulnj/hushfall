// UITest.swift: checks that need a screen: piling, riding on windows, stacking balls, every theme and button.
//   Hushfall --uitest <folder>     runs them, saves pictures of the panels and of every scene, then quits
// It never saves settings, so your own choices are not touched.
import AppKit

enum UITest {
    private static var failed = 0, total = 0
    private static func check(_ ok: Bool, _ what: String) {
        total += 1
        if !ok { failed += 1; print("FAIL  \(what)") }
    }
    private static func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    static func schedule(app: AppDelegate, folder: URL) {
        let t = Timer(timeInterval: 1.0, repeats: false) { _ in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            mechanics()
            physics()
            games()
            smoothness()
            scenes(folder)
            poses(folder)
            trails(folder)
            whole(app, folder)
            print("\(total - failed) of \(total) screen checks passed")
            exit(failed == 0 ? 0 : 1)
        }
        RunLoop.main.add(t, forMode: .default)
    }

    private static func floor(_ s: NSScreen) -> Ledge {
        let r = CGRect(x: s.frame.minX, y: s.frame.minY - 10, width: s.frame.width, height: 10)
        return Ledge(id: Ledge.floorBase, rect: r, spans: [Span(lo: r.minX, hi: r.maxX)])
    }
    private static func window(_ s: NSScreen, id: Int, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> Ledge {
        let r = CGRect(x: s.frame.minX + x, y: s.frame.minY + y, width: w, height: h)
        return Ledge(id: id, rect: r, spans: [Span(lo: r.minX + 6, hi: r.maxX - 6)])
    }

    private static func mechanics() {
        guard let s = NSScreen.screens.first else { check(false, "a screen is available"); return }
        let ground = floor(s), win = window(s, id: 7, x: 200, y: 120, w: 500, h: 260)

        let o = Overlay(screen: s, settings: Settings(), eco: 1)
        o.apply([win, ground])
        for _ in 0..<150 { o.grow(seconds: 2) }
        check((o.peak(of: 7) ?? 0) > 10, "snow piles on a window")
        check(!o.grabAreas().isEmpty, "a pile can be grabbed")
        o.apply([window(s, id: 7, x: 208, y: 124, w: 500, h: 260), ground])
        check((o.peak(of: 7) ?? 0) > 10, "snow rides along with a small move")
        o.apply([window(s, id: 7, x: 480, y: 200, w: 500, h: 260), ground])
        o.step(1.0 / 60)
        check((o.peak(of: 7) ?? 0) > 5, "the snow lets go bit by bit, not all at once")
        for _ in 0..<40 { o.step(1.0 / 60) }
        check((o.peak(of: 7) ?? 99) < 1, "a fast move shakes the snow off")
        check(o.levels.sky == deskLevel && o.levels.ledge == overlayLevel, "weather sits behind windows, piles on their tops")
        check(o.levels.ledgeShown, "the pile sheet is shown when there is a pile")
        o.apply([ground])
        check(o.peak(of: 7) == nil, "a closed window loses its pile")
        for _ in 0..<450 { o.step(1.0 / 30) }          // let the falling lumps and flakes arrive
        o.apply([ground])
        check(!o.levels.ledgeShown, "the pile sheet leaves when there is no window pile")
        o.close()

        let crowd = FriendCrowd(theme: Theme.named("snow"))
        crowd.follow([win, ground])
        let x = win.rect.minX + 200
        guard let f = crowd.add(FriendSpec(kind: "cat"), at: CGPoint(x: x, y: win.top + 180)) else { check(false, "friend added"); return }
        crowd.drop(f); wait(1.4)
        check(abs(f.foot.y - (win.top - 2)) < 2, "friend falls onto the window (\(f.foot.y) vs \(win.top))")
        check(f.window.level.rawValue > overlayLevel.rawValue, "a friend on a window is in front")
        let moved = window(s, id: 7, x: 230, y: 140, w: 500, h: 260)
        crowd.follow([moved, ground])
        check(abs(f.foot.x - (x + 30)) < 2 && abs(f.foot.y - (moved.top - 2)) < 2, "friend rides along")
        crowd.follow([ground]); wait(1.6)
        check(abs(f.foot.y - (ground.top - 2)) < 2, "friend falls to the bottom when the window goes (\(f.foot.y))")
        check(f.window.level.rawValue < 0, "a friend at the bottom stays behind windows")
        check(crowd.saved.count == 1 && crowd.saved[0].kind == "cat", "friend is saved")
        crowd.removeAll()
        for _ in 0..<3 {
            if let b = crowd.add(FriendSpec(kind: "ball"), at: CGPoint(x: x, y: ground.top + 60), balls: 1) { crowd.drop(b); wait(0.9) }
        }
        check(crowd.friends.count == 1 && crowd.friends.first?.spec.kind == "snowman", "three balls make a snowman")
        for _ in 0..<30 { crowd.spawn(FriendSpec(kind: "frog")) }
        check(crowd.friends.count == FriendCrowd.limit, "friends are limited")
        crowd.removeAll()

        // arriving from the side
        crowd.follow([ground])
        if let n = crowd.spawn(FriendSpec(kind: "bunny")) {
            let edge = min(abs(n.window.frame.minX - s.frame.minX), abs(n.window.frame.maxX - s.frame.maxX))
            check(edge < 1 && n.isPeeking, "a new friend starts by peeking from the side")
            wait(5.2)
            check(!n.isPeeking && abs(n.foot.y - (ground.top - 2)) < 2, "it then hops onto the screen (\(n.foot.y))")
            check(n.foot.x > s.frame.minX + 60 && n.foot.x < s.frame.maxX - 60, "and stands clear of the edge")
            // every click does something
            var seen = Set<Reaction>()
            for r in Reaction.allCases { crowd.perform(r, n); wait(0.3); seen.insert(r) }
            check(seen.count == Reaction.allCases.count, "every reaction plays")
            wait(2.2)
            var before = n.spec
            crowd.perform(.restyle, n); wait(0.5)
            check(n.spec != before, "restyle changes the look")
            before = n.spec
            let first = n.lastReaction
            wait(2.2); crowd.clicked(n)
            check(n.lastReaction != first, "a click never repeats the last reaction")
            wait(0.1); crowd.clicked(n); crowd.clicked(n)
            check(n.lastReaction == .tickle, "clicking quickly tickles")
        } else { check(false, "friend spawns") }
        crowd.removeAll()
        let visitor = crowd.peek(FriendSpec(kind: "cat"), overWindows: false)
        check(visitor != nil && visitor!.isPeeking && crowd.saved.isEmpty, "a visitor peeks and is not saved")
        check(visitor?.window.level.rawValue ?? 0 < 0, "an uninvited visitor stays behind your windows")
        wait(6.2)
        check(crowd.peekers.isEmpty, "the visitor leaves by itself")
        if let v = crowd.peek(FriendSpec(kind: "duck"), overWindows: true) {
            wait(1.2); crowd.clicked(v); wait(1.6)
            check(crowd.peekers.isEmpty, "a clicked visitor giggles and ducks away")
        }
    }

    /// Landing, shedding onto the window below, and brushing with the pointer. Time is stepped by hand.
    private static func physics() {
        guard let s = NSScreen.screens.first else { return }
        var set = Settings(); set.theme = "snow"; set.amount = 1.5
        let o = Overlay(screen: s, settings: set, eco: 1)
        let ground = floor(s)
        let upper = window(s, id: 21, x: 300, y: 360, w: 360, h: 160), lower = window(s, id: 22, x: 260, y: 120, w: 460, h: 140)
        o.apply([upper, lower, ground])
        let before = (o.peak(of: 21) ?? 0) + (o.peak(of: 22) ?? 0)
        for _ in 0..<600 { o.step(1.0 / 30) }
        check((o.peak(of: 21) ?? 0) + (o.peak(of: 22) ?? 0) > before + 3, "flakes land and add to the piles (\(before))")
        check(o.moteCount <= Motes.maxAll, "the number of flying flakes is limited (\(o.moteCount))")
        for _ in 0..<150 { o.grow(seconds: 2) }

        // move the upper window away quickly: its snow has to arrive on the one below
        var quiet = set; quiet.falling = false
        o.update(settings: quiet, eco: 1)
        o.apply([upper, lower, ground])
        for _ in 0..<150 { o.grow(seconds: 2) }
        for _ in 0..<200 { o.step(1.0 / 30) }
        let q = Overlay(screen: s, settings: set, eco: 1)
        q.apply([upper, window(s, id: 22, x: 260, y: 120, w: 460, h: 140), ground])
        for _ in 0..<40 { q.grow(seconds: 2) }
        var calm = set; calm.amount = 0
        q.update(settings: calm, eco: 1)
        q.clearMotes()
        q.apply([upper, lower, ground])
        let resting = q.peak(of: 22) ?? 0, floorBefore = q.peak(of: ground.id) ?? 0
        q.carve(ledge: 22, atScreenX: lower.rect.midX)
        q.apply([window(s, id: 21, x: 700, y: 380, w: 360, h: 160), lower, ground])
        for _ in 0..<12 { q.step(1.0 / 60) }
        let flying = q.moteCount
        for _ in 0..<90 { q.step(1.0 / 30) }
        check(flying > 10, "a moved window sheds its snow in clumps (\(flying))")
        check((q.peak(of: 22) ?? 0) > resting + 1 || (q.peak(of: ground.id) ?? 0) > floorBefore + 1, "the clumps land on what is below")
        q.close()

        // sweep the pointer through a pile
        o.apply([upper, lower, ground])
        for _ in 0..<100 { o.grow(seconds: 2) }
        let x = lower.rect.minX + 100, h = o.surface(of: 22, atScreenX: x)
        let count = o.moteCount
        o.brush(at: CGPoint(x: x, y: lower.top + 4), velocity: CGVector(dx: 600, dy: 0))
        check(o.surface(of: 22, atScreenX: x) < h - 3, "brushing sweeps snow off a pile (\(h))")
        check(o.moteCount > count, "and the swept snow flies")
        let still = o.surface(of: 22, atScreenX: x + 150)
        o.brush(at: CGPoint(x: x + 150, y: lower.top + 4), velocity: CGVector(dx: 2, dy: 0))
        check(abs(o.surface(of: 22, atScreenX: x + 150) - still) < 0.01, "a resting pointer leaves the snow alone")
        for _ in 0..<500 { o.step(1.0 / 30) }
        check(o.moteCount == 0, "everything comes to rest")
        o.close()
    }

    /// The new engine: wind that varies smoothly, kinds that move differently, and a steady beat on screen.
    private static func smoothness() {
        guard let s = NSScreen.screens.first else { return }
        NSApp.setActivationPolicy(.accessory)        // so the test window may be seen over a full-screen app
        let before = placement
        placement = "everywhere"
        var set = Settings(); set.theme = "snow"; set.placement = "everywhere"
        let o = Overlay(screen: s, settings: set, eco: 1)
        o.apply([window(s, id: 41, x: 200, y: 200, w: 600, h: 200), floor(s)])
        wait(4)
        let gaps = o.frameGaps.sorted()
        if gaps.count > 60 {
            let middle = gaps[gaps.count / 2], late = Double(gaps.filter { $0 > middle * 1.5 }.count) / Double(gaps.count)
            print(String(format: "smoothness: %d pictures, one every %.1f ms (%.0f a second), %.1f %% late, %d things in the air",
                         gaps.count, middle * 1000, 1 / middle, late * 100, o.moteCount))
            check(middle < 0.019, "the weather is drawn about 60 times a second")
            check(late < 0.08, "few pictures are late (\(late))")
        } else {
            check(false, "the display beat runs (\(gaps.count) pictures; is the screen locked or asleep?)")
        }
        o.close()
        placement = before
        NSApp.setActivationPolicy(.regular)
    }

    /// Pictures of each scene's weather in motion: the same moment drawn five times in a row, older ones
    /// fainter, so the path of every thing can be seen.
    private static func trails(_ folder: URL) {
        guard let s = NSScreen.screens.first else { return }
        let ids = ["snow", "autumn", "sakura", "rain", "bubbles", "party", "fireflies", "crystals"]
        var shots: [CGImage] = []
        for id in ids {
            var set = Settings(); set.theme = id; set.placement = "front"; set.wind = 0.25; set.amount = 1.2
            let before = placement
            placement = "front"
            let o = Overlay(screen: s, settings: set, eco: 1)
            o.apply([window(s, id: 51, x: 150, y: 120, w: 500, h: 200), floor(s)])
            for _ in 0..<240 { o.step(1.0 / 60) }
            var frames: [CGImage] = []
            for _ in 0..<6 { for _ in 0..<5 { o.step(1.0 / 60) }; if let p = o.weatherPicture() { frames.append(p) } }
            let size = s.frame.size
            shots.append(makeImage(720, 450, scale: 1) { ctx in
                NSColor(hex: Theme.named(id).card.0).setFill(); NSRect(x: 0, y: 0, width: 720, height: 450).fill()
                for (i, f) in frames.enumerated() {
                    ctx.setAlpha(i == frames.count - 1 ? 1 : 0.1 + 0.07 * CGFloat(i))
                    // the lower left quarter of the screen, at full size
                    ctx.draw(f, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
                }
                ctx.setAlpha(1)
                o.draw(into: ctx)
                NSAttributedString(string: id, attributes: [.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.white]).draw(at: NSPoint(x: 12, y: 420))
            })
            o.close()
            placement = before
        }
        let sheet = makeImage(1440, 1800, scale: 1) { ctx in
            for (i, shot) in shots.enumerated() { ctx.draw(shot, in: CGRect(x: CGFloat(i % 2) * 720, y: CGFloat(3 - i / 2) * 450, width: 718, height: 448)) }
        }
        try? writePNG(sheet, to: folder.appendingPathComponent("motion.png"))
        check(shots.count == ids.count, "motion pictures made")
    }

    /// Throwing, rolling, the fight, the yeti, Santa and presents.
    private static func games() {
        guard let s = NSScreen.screens.first else { return }
        let ground = floor(s)
        let crowd = FriendCrowd(theme: Theme.named("snow"))
        var bursts = 0
        crowd.onBurst = { _ in bursts += 1 }
        crowd.follow([ground])
        let y = ground.top - 2
        guard let cat = crowd.add(FriendSpec(kind: "cat"), at: CGPoint(x: s.frame.midX + 180, y: y)),
              let ball = crowd.add(FriendSpec(kind: "ball"), at: CGPoint(x: s.frame.midX - 120, y: y + 40), balls: 1) else { check(false, "players"); return }
        crowd.drop(cat); crowd.drop(ball); wait(1)
        crowd.throwBall(ball, velocity: CGVector(dx: 700, dy: 260))
        check(crowd.projectiles.count == 1 && crowd.friends.count == 1, "a thrown ball flies")
        wait(1.5)
        check(crowd.projectiles.isEmpty && bursts == 1, "and bursts (\(bursts))")

        bursts = 0
        check(crowd.snowFight(rounds: 4), "a fight starts, a visitor joining in")
        check(crowd.peekers.count == 1 && !crowd.snowFight(), "only one fight at a time")
        wait(1.2 + 4 * 1.25 + 2)
        check(bursts >= 3, "balls are thrown back and forth (\(bursts))")
        check(!crowd.fighting && crowd.peekers.isEmpty && crowd.projectiles.isEmpty, "the fight ends and tidies up")
        crowd.removeAll()

        // the yeti, left alone: takes the snowman, which comes back
        guard let man = crowd.add(FriendSpec(kind: "snowman"), at: CGPoint(x: s.frame.minX + 300, y: y)) else { check(false, "snowman"); return }
        crowd.drop(man); wait(0.5)
        check(crowd.yetiRaid(hurry: 3) != nil, "the yeti arrives")
        wait(2.2)
        check(crowd.stolen === man, "he picks up the snowman")
        wait(1.6)
        check(crowd.raid == nil && !man.window.isVisible && crowd.friends.count == 1, "and carries it off, without losing it")
        wait(8.5)
        check(man.window.isVisible, "the snowman comes back")
        // clicked in time: he runs and lets go
        wait(1)
        man.standUp(); man.foot = CGPoint(x: s.frame.minX + 300, y: y)
        if let yeti = crowd.yetiRaid(hurry: 3) {
            wait(1.9); crowd.clicked(yeti); wait(2)
            check(crowd.raid == nil && crowd.peekers.isEmpty && man.window.isVisible && !man.isHeld, "shooing the yeti saves the snowman")
        } else { check(false, "second raid") }
        crowd.removeAll()

        if let gift = crowd.dropPresent(at: CGPoint(x: s.frame.midX, y: y + 200)) {
            wait(1.2)
            check(crowd.saved.isEmpty, "a present is not saved as a friend")
            crowd.clicked(gift); wait(0.8)
            check(crowd.friends.count == 1 && crowd.friends[0].spec.kind != "gift", "opening a present brings a friend")
        } else { check(false, "present") }
        crowd.removeAll()
        // things that start by themselves stay behind your windows
        if let y2 = crowd.yetiRaid(hurry: 3, over: false) { check(y2.window.level.rawValue < 0, "an uninvited yeti stays behind") }
        crowd.removeAll()
        check(crowd.snowFight(rounds: 1, over: false) && crowd.peekers.allSatisfy { $0.window.level.rawValue < 0 }, "an uninvited fight stays behind")
        wait(4.4)
        crowd.removeAll()
        if let g2 = crowd.dropPresent(at: CGPoint(x: s.frame.midX, y: y + 60), over: false) { wait(0.8); check(g2.window.level.rawValue < 0, "an uninvited present stays behind") }
        crowd.removeAll()

        // Santa, rolling a ball by sweeping, lightning, meteors, fireflies
        var set = Settings(); set.theme = "snow"; set.falling = false
        let o = Overlay(screen: s, settings: set, eco: 1)
        let win = window(s, id: 31, x: 200, y: 200, w: 600, h: 200)
        o.apply([win, ground])
        for _ in 0..<150 { o.grow(seconds: 2) }
        var calm = set; calm.falling = true; o.update(settings: calm, eco: 1); for _ in 0..<150 { o.grow(seconds: 2) }
        var rolled = 0
        o.onRolled = { _ in rolled += 1 }
        for k in 0..<40 { let x = win.rect.minX + 40 + CGFloat(k) * 7; o.brush(at: CGPoint(x: x, y: win.top + 3), velocity: CGVector(dx: 140, dy: 0)) }
        check(rolled >= 1, "sweeping gently rolls a snowball (\(rolled))")
        var dropped: CGPoint?
        o.sendSanta(over: true) { dropped = $0 }
        check(o.santaLayer != nil, "Santa sets off")
        wait(Double((s.frame.width + 400) / 170) + 0.8)
        check(dropped != nil && s.frame.contains(dropped ?? .zero), "he drops a present on the screen")
        check(o.santaLayer == nil, "and flies away")
        o.burst(at: CGPoint(x: win.rect.midX, y: win.top + 2)); o.lightning(); o.meteor(); wait(1.2)
        var night = calm; night.theme = "fireflies"; o.update(settings: night, eco: 1)
        o.gatherFireflies(at: CGPoint(x: s.frame.midX, y: s.frame.midY))
        check(o.gathered != nil, "fireflies gather round a resting pointer")
        o.scatterFireflies(); wait(0.8)
        check(o.gathered == nil, "and scatter when it moves")
        o.close()
    }

    /// Every kind laughing and waving, to check that the moving pieces sit in the right places.
    private static func poses(_ folder: URL) {
        var shots: [CGImage] = []
        for k in FriendArt.kinds {
            let f = Friend(spec: FriendSpec(kind: k.id, hat: k.id == "robot" ? "grad" : "none"))
            f.redraw(theme: Theme.named("snow"))
            f.holdPose()
            f.say("Hi!", seconds: 5)
            shots.append(makeImage(Friend.size.width, Friend.size.height) { ctx in
                NSColor(hex: 0x16213F).setFill(); NSRect(origin: .zero, size: Friend.size).fill()
                f.draw(into: ctx)
            })
        }
        let w = Friend.size.width, h = Friend.size.height
        let rows = (shots.count + 5) / 6
        let sheet = makeImage(w * 6, h * CGFloat(rows)) { ctx in
            for (i, shot) in shots.enumerated() { ctx.draw(shot, in: CGRect(x: CGFloat(i % 6) * w, y: CGFloat(rows - 1 - i / 6) * h, width: w, height: h)) }
        }
        try? writePNG(sheet, to: folder.appendingPathComponent("poses.png"))
    }

    /// A still picture of each theme: pretend windows with their piles and friends (falling things not included).
    private static func scenes(_ folder: URL) {
        guard let s = NSScreen.screens.first else { return }
        var shots: [(String, CGImage)] = []
        for t in Theme.all {
            var set = Settings(); set.theme = t.id; set.lights = t.id == "christmas"; set.falling = true
            let o = Overlay(screen: s, settings: set, eco: 1)
            let ledges = [window(s, id: 11, x: 60, y: 60, w: 300, h: 150), window(s, id: 12, x: 420, y: 40, w: 260, h: 100), floor(s)]
            o.apply(ledges)
            for _ in 0..<150 { o.grow(seconds: 2) }
            let img = makeImage(720, 300) { ctx in
                NSGradient(starting: NSColor(hex: t.card.0), ending: NSColor(hex: 0x05070F))!.draw(in: NSRect(x: 0, y: 0, width: 720, height: 300), angle: 90)
                for l in ledges.prefix(2) {
                    let r = l.rect.offsetBy(dx: -s.frame.minX, dy: -s.frame.minY)
                    NSColor(hex: 0x22252F).setFill(); NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).fill()
                    for (i, c) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
                        NSColor(hex: UInt32(c)).setFill(); NSBezierPath(ovalIn: NSRect(x: r.minX + 12 + CGFloat(i) * 18, y: r.maxY - 24, width: 11, height: 11)).fill()
                    }
                }
                o.draw(into: ctx)
                ctx.draw(FriendArt.render(FriendSpec(kind: t.friend, hat: "none", neck: "redscarf")),
                         in: CGRect(x: 150, y: 205, width: FriendArt.canvas.width * 0.57, height: FriendArt.canvas.height * 0.57))
                NSAttributedString(string: t.name, attributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.white])
                    .draw(at: NSPoint(x: 600, y: 270))
            }
            o.close()
            shots.append((t.id, img))
        }
        let sheet = makeImage(1440, 1800, scale: 1) { ctx in
            for (i, shot) in shots.enumerated() {
                ctx.draw(shot.1, in: CGRect(x: CGFloat(i % 2) * 720, y: CGFloat(5 - i / 2) * 300, width: 718, height: 298))
            }
        }
        try? writePNG(sheet, to: folder.appendingPathComponent("scenes.png"))
    }

    private static func picture(of view: NSView, to url: URL) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let img = rep.cgImage else { return }
        let w = view.bounds.width, h = view.bounds.height
        let out = makeImage(w, h) { ctx in
            NSColor(hex: 0x23252E).setFill(); NSRect(x: 0, y: 0, width: w, height: h).fill()
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        try? writePNG(out, to: url)
    }

    private static func whole(_ app: AppDelegate, _ folder: URL) {
        check(app.hotKeyResults == [0, 0], "both keyboard shortcuts registered \(app.hotKeyResults)")
        app.crowd.removeAll()
        check(app.live.theme == DayPlan.mood(at: Date(), plan: app.settings.dayPlan).theme, "follows the day at start")
        app.change { $0.dayPlan = ["rain", "rain", "rain", "rain"] }
        check(app.live.theme == "rain", "your plan for the day is used")
        for t in Theme.all { app.pick(theme: t.id); app.callVisitor(); wait(0.35); app.shakePiles(); wait(0.1) }
        check(app.live.theme == Theme.all.last!.id && !app.settings.followDay, "every theme starts when picked")
        for p in ["front", "everywhere", "behind"] { app.change { $0.placement = p }; wait(0.4) }
        check(app.settings.placement == "behind", "every placement starts")
        app.change { $0.followDay = false; $0.theme = "snow"; $0.lights = true; $0.wind = 0.5; $0.amount = 2; $0.depth = 1.5; $0.size = 1.4; $0.speed = 0.6 }
        app.change { $0.falling = false; $0.piles = false; $0.glow = false; $0.visitors = false; $0.grab = false }
        app.change { $0 = Settings() }
        app.togglePause(); wait(0.2)
        check(app.paused, "pause")
        app.togglePause(); wait(0.2)
        check(!app.paused, "resume")
        app.change { $0.visitors = false }
        app.togglePause(); wait(0.2); app.togglePause(); wait(0.3)
        app.crowd.removeAll()
        app.buildFriend(); wait(0.2)
        check(app.wardrobeIsOpen, "building a friend opens the building window")
        app.closeWardrobe(); app.addRandomFriend(); wait(5.2)
        check(app.crowd.friends.count == 2, "friends added from the controls (\(app.crowd.friends.map { $0.spec.kind }))")
        if let f = app.crowd.friends.first { app.crowd.clicked(f); wait(0.2); check(!app.wardrobeIsOpen, "clicking a friend plays, it opens nothing") }
        app.santa(); app.snowFight(); wait(0.3)
        app.yeti(); wait(0.3)
        app.change { $0.mainScreenOnly = true }; wait(0.3); app.change { $0.mainScreenOnly = false }
        app.togglePause(); wait(0.3); app.togglePause(); wait(0.3)
        check(app.crowd.projectiles.isEmpty && app.crowd.raid == nil, "pausing ends the games cleanly")
        app.crowd.removeAll(); app.addRandomFriend(); app.addRandomFriend(); wait(5.2)
        app.sayHi(); wait(0.3)
        check(app.crowd.peekers.count == 1, "Say hi brings a visitor")
        app.showControls(); wait(0.5)
        if let v = app.controlView { picture(of: v, to: folder.appendingPathComponent("controls.png")) } else { check(false, "control window opens") }
        if let f = app.crowd.friends.first, let v = app.openWardrobe(for: f) { wait(0.3); picture(of: v, to: folder.appendingPathComponent("wardrobe.png")) }
        else { check(false, "wardrobe opens") }
        app.surprise(); wait(0.3)
    }
}
