// SelfTest.swift: checks that need no screen, and pictures of all the artwork.
//   Hushfall --selftest            runs the checks
//   Hushfall --render <folder>     writes sheets of friends, outfits, themes and falling things as PNG
//   Hushfall --bench <seconds>     runs for real, prints its processor and memory use, then quits
import AppKit
import simd

enum SelfTest {
    static func run() -> Int32 {
        var failed = 0, total = 0
        func check(_ ok: Bool, _ what: String) {
            total += 1
            if !ok { failed += 1; print("FAIL  \(what)") }
        }

        // visible parts of a ledge
        check(subtractSpans(Span(lo: 0, hi: 100), []) == [Span(lo: 0, hi: 100)], "nothing in front")
        check(subtractSpans(Span(lo: 0, hi: 100), [Span(lo: 30, hi: 60)]) == [Span(lo: 0, hi: 30), Span(lo: 60, hi: 100)], "cut in the middle")
        check(subtractSpans(Span(lo: 0, hi: 100), [Span(lo: -10, hi: 200)]).isEmpty, "fully covered")
        check(subtractSpans(Span(lo: 0, hi: 100), [Span(lo: 5, hi: 100)]).isEmpty, "slivers dropped")
        check(cocoaRect(fromQuartz: CGRect(x: 10, y: 20, width: 100, height: 50), primaryHeight: 900)
              == CGRect(x: 10, y: 830, width: 100, height: 50), "coordinates flipped")

        let screen = (frame: CGRect(x: 0, y: 0, width: 1500, height: 960), visible: CGRect(x: 0, y: 70, width: 1500, height: 857))
        let wins = [RawWindow(id: 1, rect: CGRect(x: 400, y: 200, width: 400, height: 500), layer: 0),
                    RawWindow(id: 2, rect: CGRect(x: 200, y: 150, width: 800, height: 400), layer: 0),
                    RawWindow(id: 3, rect: CGRect(x: 0, y: 70, width: 1500, height: 857), layer: 0),
                    RawWindow(id: 4, rect: CGRect(x: 10, y: 10, width: 60, height: 30), layer: 0)]
        let l = windowLedges(wins, screens: [screen])
        check(l.count == 3, "small windows ignored")
        check(l[0].spans == [Span(lo: 406, hi: 794)], "front window fully visible")
        check(l[1].spans == [Span(lo: 206, hi: 400), Span(lo: 800, hi: 994)], "back window partly covered")
        check(l[2].spans.isEmpty, "maximised window gets no pile")

        let wide = windowLedges([RawWindow(id: 9, rect: CGRect(x: 20, y: 80, width: 1300, height: 760), layer: 0)], screens: [screen])
        check(wide[0].spans.isEmpty, "a big working window is left alone")
        let near = windowLedges([RawWindow(id: 1, rect: CGRect(x: 300, y: 520, width: 200, height: 300), layer: 0),
                                 RawWindow(id: 2, rect: CGRect(x: 200, y: 150, width: 800, height: 350), layer: 0)], screens: [screen])
        check(near[1].spans == [Span(lo: 206, hi: 300), Span(lo: 500, hi: 994)], "a pile never covers a window in front")

        // follow the day
        func at(_ m: Int, _ d: Int, _ h: Int, _ plan: [String] = ["auto", "auto", "auto", "auto"]) -> String {
            DayPlan.mood(month: m, day: d, hour: h, plan: plan).theme
        }
        check([5, 6, 10, 11, 16, 17, 21, 22].map { DayPlan.part(hour: $0) } == [3, 0, 0, 1, 1, 2, 2, 3], "parts of the day")
        check(at(11, 27, 10) == "autumn" && at(11, 27, 23) == "space", "late autumn day and night")
        check(at(12, 5, 12) == "snow" && at(12, 5, 19) == "christmas" && at(12, 25, 9) == "christmas", "December")
        check(at(4, 2, 12) == "sakura" && at(7, 2, 12) == "bubbles" && at(7, 2, 23) == "fireflies", "spring and summer")
        check(at(10, 31, 20) == "halloween" && at(2, 14, 12) == "love" && at(1, 1, 3) == "party", "special days")
        check(at(10, 31, 20, ["auto", "auto", "rain", "auto"]) == "rain", "your own choice wins")
        for m in 1...12 { for h in [8, 13, 19, 1] { check(Theme.all.contains { $0.id == at(m, 15, h) }, "month \(m) hour \(h) has a theme") } }

        // how things move
        var air = Air(); air.wind = 0.3
        var biggestJump: Float = 0, last = air.flow(at: SIMD2(300, 300)), gusts: [Float] = []
        for _ in 0..<3600 { air.advance(1.0 / 60); let v = air.flow(at: SIMD2(300, 300)); biggestJump = max(biggestJump, simd_distance(v, last)); last = v; gusts.append(air.gust) }
        check(biggestJump < 3, "the wind changes smoothly (\(biggestJump))")
        check(gusts.max()! - gusts.min()! > 15, "and has gusts")
        check(simd_distance(air.flow(at: SIMD2(300, 300)), air.flow(at: SIMD2(312, 306))) < 8, "neighbouring flakes feel nearly the same air")
        let calm = air.flow(at: SIMD2(500, 400))
        air.stir(at: SIMD2(500, 400), velocity: SIMD2(600, 0))
        let stirred = simd_distance(air.flow(at: SIMD2(510, 405)), calm)
        check(stirred > 100, "the pointer leaves a wake (\(stirred))")
        for _ in 0..<120 { air.advance(1.0 / 60) }
        check(air.wakes.isEmpty, "which dies away")
        func run(_ m: Manner, fall: Float, seconds: Float = 6) -> (path: [SIMD2<Float>], squeeze: [Float]) {
            var p = Particle(at: SIMD2(500, 900), manner: m, cell: 0, size: 1, depth: 1, alpha: 1, fall: fall, phase: 1, rate: 1.6, front: true, lands: false)
            p.velocity = SIMD2(0, -fall)
            var still = Air(); var path: [SIMD2<Float>] = [], sq: [Float] = []
            for _ in 0..<Int(seconds * 60) { still.advance(1.0 / 60); p.advance(1.0 / 60, air: still); path.append(p.at); sq.append(p.look().wide) }
            return (path, sq)
        }
        let leaf = run(.leaf, fall: 45), flake = run(.snow, fall: 45)
        func turns(_ path: [SIMD2<Float>]) -> Int { var n = 0; for i in 2..<path.count where (path[i].x - path[i-1].x) * (path[i-1].x - path[i-2].x) < 0 { n += 1 }; return n }
        func swing(_ path: [SIMD2<Float>]) -> Float { path.map { $0.x }.max()! - path.map { $0.x }.min()! }
        check(turns(leaf.path) >= 2 && swing(leaf.path) > swing(flake.path), "a leaf swings from side to side (\(swing(leaf.path)) against \(swing(flake.path)))")
        check(leaf.squeeze.min()! < 0.25 && leaf.squeeze.max()! > 0.9, "and flips over")
        check(flake.path.last!.y < 800 && run(.bubble, fall: -45).path.last!.y > 1000, "snow falls, bubbles rise")
        check(zip(flake.path, flake.path.dropFirst()).allSatisfy { simd_distance($0, $1) < 3 }, "no jumps from one picture to the next")
        for name in Theme.all.flatMap({ $0.flakes.map { $0.image } }) { _ = Manner.of(name) }
        check(Manner.of("leafRed") == .leaf && Manner.of("rain") == .rain && Manner.of("octaBlue") == .crystal, "each picture moves in its own manner")
        var shedder = PileModel(width: 100, maxDepth: 20, seed: 2); for _ in 0..<300 { shedder.grow(by: 0.5) }
        check(shedder.take(from: 40, to: 60) > 5 && shedder.heights[12] == 0 && shedder.heights[2] > 0, "a stretch of snow can be taken away")

        // piles
        var p = PileModel(width: 300, maxDepth: 20, seed: 4)
        check(p.peak == 0 && !p.isFull, "starts empty")
        for _ in 0..<2000 { p.grow(by: 0.3) }
        check(p.peak <= 20.0001 && p.peak > 10, "grows and stops at the limit (\(p.peak))")
        check(p.isFull && !p.grow(by: 1), "full pile costs nothing")
        p.carve(at: 150, radius: 30)
        check(p.heights[Int(150 / PileModel.step)] < 2, "scooping removes snow")
        p.clear(upTo: 300); check(p.peak <= 1.5, "plow clears")
        p.heap(at: 200, radius: 30, height: 25); check(abs(p.peak - 25) < 1.5, "plow leaves a heap")
        p.reset(); check(p.peak == 0, "reset")
        var q = PileModel(width: 200, maxDepth: 20, seed: 9)
        q.deposit(at: 100, amount: 8, radius: 14)
        check(q.heights[25] > 2 && q.heights[2] == 0, "a flake raises the pile where it lands")
        for _ in 0..<200 { q.deposit(at: 100, amount: 4, radius: 14) }
        check(q.peak <= 27.1, "a heap stays within bounds (\(q.peak))")
        q.deposit(at: -50, amount: 4, radius: 10); q.deposit(at: 900, amount: 4, radius: 10)
        check(q.peak <= 27.1, "landing outside the ledge is safe")
        check(PileModel(width: 1, maxDepth: 5, seed: 1).heights.count >= 2, "tiny width is safe")

        // settings
        var s = Settings(); s.theme = "rain"; s.friends = [SavedFriend(kind: "cat", hat: "grad", face: "none", neck: "bell", tint: 2, x: 100)]
        let data = try! JSONEncoder().encode(s)
        check((try? JSONDecoder().decode(Settings.self, from: data)) == s, "settings survive saving")
        let old = try? JSONDecoder().decode(Settings.self, from: Data(#"{"theme":"autumn"}"#.utf8))
        check(old?.theme == "autumn" && old?.amount == 1, "old settings file still opens")

        // catalogues
        if let cut = FriendArt.piece(FriendSpec(kind: "snowman"), .eyes) {
            let a = FriendArt.anchors("snowman")
            check(cut.rect.contains(CGPoint(x: 60 - a.eyeGap, y: a.eyeY)) && cut.rect.height < 20, "cut-out pieces keep their place (\(cut.rect))")
        }
        check(Set(Theme.all.map { $0.id }).count == Theme.all.count, "theme ids unique")
        for t in Theme.all {
            check(FriendArt.kinds.contains { $0.id == t.friend }, "\(t.id): friend exists")
            check(!t.flakes.isEmpty && (t.litter + t.flakes.map { $0.image } + ["plow", "wheel", "puff", "note", "lump", "grain", "santa", "deer", "deerLeg"]).allSatisfy { visibleShare(Art.image($0)) > 0.005 },
                  "\(t.id): every picture is drawn")
        }
        // every choice must change the picture, otherwise a button does nothing
        let base = FriendSpec(kind: "snowman")
        func pixels(_ s: FriendSpec) -> Data { FriendArt.render(s, scale: 1).dataProvider!.data! as Data }
        let plain = pixels(base)
        for h in FriendArt.hats.dropFirst() { var v = base; v.hat = h.id; check(pixels(v) != plain, "hat \(h.id) is drawn") }
        for h in FriendArt.faces.dropFirst() { var v = base; v.face = h.id; check(pixels(v) != plain, "face \(h.id) is drawn") }
        for h in FriendArt.necks.dropFirst() { var v = base; v.neck = h.id; check(pixels(v) != plain, "neck \(h.id) is drawn") }
        for o in FriendArt.outfits.dropFirst() { var v = base; v.clothes = o.id; check(pixels(v) != plain, "clothes \(o.id) are drawn") }
        for o in FriendArt.helds.dropFirst() { var v = base; v.held = o.id; check(pixels(v) != plain, "held thing \(o.id) is drawn") }
        let bare = pixels(FriendSpec(kind: "tree"))
        for d in FriendArt.decorations { check(pixels(FriendSpec(kind: "tree", decor: [d.id])) != bare, "decoration \(d.id) is drawn") }
        check(visibleShare(FriendArt.render(FriendSpec(kind: "gift"), scale: 1)) > 0.08, "the present is drawn")
        let older = try? JSONDecoder().decode(Settings.self, from: Data(#"{"friends":[{"kind":"cat","hat":"none","face":"none","neck":"none","tint":0,"x":5}]}"#.utf8))
        check(older?.friends.count == 1 && older?.friends.first?.clothes == nil, "friends saved by the older version still open")
        for k in FriendArt.kinds {
            let a = pixels(FriendSpec(kind: k.id)), b = pixels(FriendSpec(kind: k.id, tint: 2))
            check(visibleShare(FriendArt.render(FriendSpec(kind: k.id), scale: 1)) > 0.08, "\(k.id) is drawn")
            check(a != b, "\(k.id) takes a colour")
            let spec = FriendSpec(kind: k.id)
            for (parts, name) in [(FriendArt.Parts.base, "body"), (.eyes, "eyes"), (.arm, "arm"), (.happyEyes, "laughing eyes"), (.laugh, "laughing mouth")] {
                check(FriendArt.piece(spec, parts) != nil, "\(k.id) has a moving \(name)")
            }
        }
        print("\(total - failed) of \(total) checks passed")
        return failed == 0 ? 0 : 1
    }

    /// Share of a picture that is not see-through.
    private static func visibleShare(_ img: CGImage) -> Double {
        guard let d = img.dataProvider?.data as Data? else { return 0 }
        var n = 0
        for y in 0..<img.height { for x in 0..<img.width where d[y * img.bytesPerRow + x * 4 + 3] > 20 { n += 1 } }
        return Double(n) / Double(img.width * img.height)
    }

    // MARK: Pictures

    static func render(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func sheet(_ name: String, _ items: [(String, CGImage)], cols: Int, cell: CGSize, background: UInt32 = 0x16213F) throws {
            let rows = (items.count + cols - 1) / cols
            let img = makeImage(CGFloat(cols) * cell.width, CGFloat(rows) * cell.height) { ctx in
                NSColor(hex: background).setFill()
                NSRect(x: 0, y: 0, width: CGFloat(cols) * cell.width, height: CGFloat(rows) * cell.height).fill()
                for (i, item) in items.enumerated() {
                    let x = CGFloat(i % cols) * cell.width, y = CGFloat(rows - 1 - i / cols) * cell.height
                    let w = CGFloat(item.1.width) / 2, h = CGFloat(item.1.height) / 2
                    let k = min(1.0, min((cell.width - 8) / w, (cell.height - 20) / h))
                    ctx.draw(item.1, in: CGRect(x: x + (cell.width - w * k) / 2, y: y + 16, width: w * k, height: h * k))
                    NSAttributedString(string: item.0, attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.white])
                        .draw(at: NSPoint(x: x + 6, y: y + 3))
                }
            }
            try writePNG(img, to: dir.appendingPathComponent(name))
        }
        let c = CGSize(width: 130, height: 190)
        try sheet("friends.png", FriendArt.kinds.map { ($0.name, FriendArt.render(FriendSpec(kind: $0.id))) }, cols: 6, cell: c)
        try sheet("hats.png", FriendArt.hats.enumerated().map { i, h in
            (h.name, FriendArt.render(FriendSpec(kind: FriendArt.kinds[i % 12].id, hat: h.id))) }, cols: 8, cell: c)
        try sheet("clothes.png", FriendArt.outfits.enumerated().map { i, o in
            (o.name, FriendArt.render(FriendSpec(kind: ["snowman", "cat", "penguin", "bear", "yeti", "bunny"][i % 6], clothes: o.id))) }, cols: 6, cell: c)
        try sheet("held.png", FriendArt.helds.enumerated().map { i, o in
            (o.name, FriendArt.render(FriendSpec(kind: ["snowman", "cat", "bear", "yeti"][i % 4], held: o.id))) }, cols: 6, cell: c)
        try sheet("trees.png", ([("Bare", [])] + FriendArt.decorations.map { ($0.name, [$0.id]) } + [("All of them", FriendArt.decorations.map { $0.id })]).map {
            ($0.0, FriendArt.render(FriendSpec(kind: "tree", decor: $0.1))) }, cols: 5, cell: c)
        try sheet("sky.png", ["santa", "deer", "deerLeg", "lump", "grain"].map { ($0, Art.image($0)) }, cols: 5, cell: CGSize(width: 130, height: 120))
        try sheet("faces.png", FriendArt.faces.enumerated().map { i, h in
            (h.name, FriendArt.render(FriendSpec(kind: ["snowman", "cat", "penguin", "bear"][i % 4], face: h.id))) }, cols: 6, cell: c)
        try sheet("necks.png", FriendArt.necks.enumerated().map { i, h in
            (h.name, FriendArt.render(FriendSpec(kind: ["snowman", "bunny", "duck", "ghost"][i % 4], neck: h.id))) }, cols: 6, cell: c)
        try sheet("falling.png", Theme.all.flatMap { t in t.flakes.map { $0.image }.map { ("\(t.id) \($0)", Art.image($0)) } },
                  cols: 8, cell: CGSize(width: 130, height: 120))
        try sheet("postcards.png", Theme.all.map { ($0.name, Wardrobe.postcard(FriendSpec(kind: $0.friend, hat: "santa", neck: "redscarf"), theme: $0)) },
                  cols: 6, cell: CGSize(width: 280, height: 370))
    }
}

// MARK: - Measuring

enum Bench {
    private static func cpuSeconds() -> Double {
        var u = rusage(); getrusage(RUSAGE_SELF, &u)
        func t(_ v: timeval) -> Double { Double(v.tv_sec) + Double(v.tv_usec) / 1e6 }
        return t(u.ru_utime) + t(u.ru_stime)
    }
    private static func memoryMB() -> Double {          // the same "Memory" number Activity Monitor shows
        var info = task_vm_info_data_t()
        var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
        }
        return r == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    static func schedule(seconds: Double, app: AppDelegate, shot: String?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { ["snowman", "cat", "penguin"].forEach { app.crowd.spawn(FriendSpec(kind: $0)) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let c0 = cpuSeconds(), t0 = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                let used = (cpuSeconds() - c0) / Date().timeIntervalSince(t0) * 100
                let found = SurfaceScanner().scan()
                print(String(format: "theme %@: processor %.2f %% of one core, memory %.1f MB, ledges seen %d, screens %d",
                             app.settings.theme, used, memoryMB(), found.count, NSScreen.screens.count))
                for l in found { print("  ledge \(l.id) top \(Int(l.top)) x \(Int(l.rect.minX))...\(Int(l.rect.maxX)) visible parts \(l.spans.count)") }
                if shot != nil { app.togglePause(); print(String(format: "paused: memory %.1f MB", memoryMB())) }
                exit(0)
            }
        }
    }
}
