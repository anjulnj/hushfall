// Panel.swift: the control window with the theme cards, sliders, switches and buttons.
// It is built when opened and thrown away when closed. Used by: App.swift.
import AppKit
import ServiceManagement

private final class FlippedView: NSView { override var isFlipped: Bool { true } }

final class ControlPanel: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 520, height: 872)
    private(set) var window: NSWindow?
    private unowned let app: AppDelegate
    private var body = FlippedView()

    init(app: AppDelegate) { self.app = app }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: ControlPanel.size),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Hushfall"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)
            w.contentView = glassView(ControlPanel.size, radius: 0)
            w.delegate = self
            w.center()
            window = w
            build()
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        body = FlippedView()
    }

    /// Redraws the controls after something changed from the menu or a shortcut.
    func refresh() { if window != nil { build() } }

    private func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ frame: NSRect, _ alpha: CGFloat = 1) {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = NSColor(white: 1, alpha: alpha)
        l.frame = frame
        body.addSubview(l)
    }

    private func build() {
        guard let root = window?.contentView else { return }
        body.removeFromSuperview()
        body = FlippedView(frame: root.bounds)
        root.addSubview(body)
        let s = app.settings, theme = Theme.named(app.live.theme)
        let W = ControlPanel.size.width

        // Header: a strip in the theme's colours
        let head = NSView(frame: NSRect(x: 0, y: 0, width: W, height: 96))
        head.wantsLayer = true
        let g = CAGradientLayer()
        g.frame = head.bounds
        g.colors = [NSColor(hex: theme.card.0).cgColor, NSColor(hex: theme.card.1).cgColor]
        g.startPoint = CGPoint(x: 0, y: 0.5); g.endPoint = CGPoint(x: 1, y: 0.5)
        head.layer?.addSublayer(g)
        body.addSubview(head)
        text("\(theme.icon)  \(theme.name)", 26, .bold, NSRect(x: 22, y: 34, width: 300, height: 34))
        text(app.paused ? "Paused" : "Running  ·  ⌃⌥⌘S pauses  ·  ⌃⌥⌘Q quits", 11.5, .medium, NSRect(x: 24, y: 70, width: 330, height: 16), 0.85)
        body.addSubview(pillButton(app.paused ? "▶  Resume" : "❚❚  Pause", NSRect(x: W - 140, y: 38, width: 118, height: 32), target: self, action: #selector(pause)))

        // Follow the day, or pick by hand
        let mode = NSSegmentedControl(labels: ["Follow the day", "I pick the scene"], trackingMode: .selectOne, target: self, action: #selector(modePicked(_:)))
        mode.selectedSegment = s.followDay ? 0 : 1
        mode.frame = NSRect(x: 18, y: 106, width: W - 36, height: 26)
        body.addSubview(mode)
        let now = DayPlan.part(hour: Calendar.current.component(.hour, from: Date()))
        for (i, name) in DayPlan.parts.enumerated() {
            let x = 18 + CGFloat(i) * 122
            text(s.followDay && i == now ? "\(name)  · now" : name, 11, .semibold, NSRect(x: x + 4, y: 138, width: 112, height: 15), s.followDay ? 0.9 : 0.4)
            let pop = NSPopUpButton(frame: NSRect(x: x, y: 154, width: 118, height: 26))
            pop.controlSize = .small
            pop.font = .systemFont(ofSize: 11)
            pop.addItems(withTitles: ["Season"] + Theme.all.map { "\($0.icon) \($0.name)" })
            let chosen = i < s.dayPlan.count ? s.dayPlan[i] : "auto"
            pop.selectItem(at: Theme.all.firstIndex { $0.id == chosen }.map { $0 + 1 } ?? 0)
            pop.tag = i
            pop.target = self; pop.action = #selector(planned(_:))
            pop.isEnabled = s.followDay
            pop.setAccessibilityLabel("Scene for the \(name.lowercased())")
            body.addSubview(pop)
        }

        // Theme cards (the ringed one is on screen now)
        let cols = 6, cw: CGFloat = 76, ch: CGFloat = 62, gap: CGFloat = 6
        for (i, t) in Theme.all.enumerated() {
            let f = NSRect(x: 18 + CGFloat(i % cols) * (cw + gap), y: 188 + CGFloat(i / cols) * (ch + gap), width: cw, height: ch)
            body.addSubview(Tile(frame: f, image: nil, title: t.name, selected: t.id == theme.id,
                                 colours: (NSColor(hex: t.card.0), NSColor(hex: t.card.1)), emoji: t.icon) { [weak self] in
                self?.app.pick(theme: t.id)
            })
        }

        // Where it shows
        text("Show it", 12.5, .semibold, NSRect(x: 22, y: 329, width: 80, height: 18))
        let place = NSSegmentedControl(labels: ["Behind my windows", "In front", "Front + full screen"], trackingMode: .selectOne,
                                       target: self, action: #selector(placed(_:)))
        place.selectedSegment = ["behind", "front", "everywhere"].firstIndex(of: s.placement) ?? 0
        place.frame = NSRect(x: 112, y: 325, width: W - 130, height: 26)
        place.setAccessibilityLabel("Where it shows")
        body.addSubview(place)

        // Sliders
        var y: CGFloat = 364
        let sliders: [(String, Double, Double, Double, Int)] = [
            ("Amount", s.amount, 0.1, 2.5, 0), ("Wind", s.wind, -1, 1, 1), ("Size", s.size, 0.5, 2, 2),
            ("Speed", s.speed, 0.3, 2.2, 3), ("Pile depth", s.depth, 0.3, 2.2, 4)]
        for (name, value, lo, hi, tag) in sliders {
            text(name, 12.5, .semibold, NSRect(x: 22, y: y + 3, width: 90, height: 18))
            let sl = NSSlider(value: value, minValue: lo, maxValue: hi, target: self, action: #selector(slid(_:)))
            sl.tag = tag
            sl.isContinuous = false
            sl.frame = NSRect(x: 112, y: y, width: W - 134, height: 22)
            sl.setAccessibilityLabel(name)
            body.addSubview(sl)
            y += 27
        }

        // Switches, two to a row
        y += 8
        let switches: [(String, Bool, Int)] = [
            ("Weather falling", s.falling, 0), ("Piles on windows", s.piles, 1), ("Fairy lights", s.lights, 2),
            ("Sky glow", s.glow, 3), ("Peek in now and then", s.visitors, 4), ("Pull balls from piles", s.grab, 5),
            ("Save battery", s.ecoOnBattery, 6), ("Show in Dock", s.showDockIcon, 7),
            ("Start when I log in", SMAppService.mainApp.status == .enabled, 8),
            ("Peek over my windows", s.peekOver, 9),
            ("Main screen only", s.mainScreenOnly, 10)]
        for (i, item) in switches.enumerated() {
            let x: CGFloat = i % 2 == 0 ? 22 : W / 2 + 10
            let ry = y + CGFloat(i / 2) * 27
            text(item.0, 12.5, .regular, NSRect(x: x, y: ry + 2, width: 180, height: 18))
            let sw = NSSwitch(frame: NSRect(x: x + W / 2 - 76, y: ry, width: 40, height: 22))
            sw.controlSize = .small
            sw.state = item.1 ? .on : .off
            sw.tag = item.2
            sw.target = self
            sw.action = #selector(switched(_:))
            sw.setAccessibilityLabel(item.0)
            body.addSubview(sw)
        }
        y += 6 * 27 + 10

        // Friends: your own ones in a row (click to change), then ways to get more
        text("Friends", 15, .bold, NSRect(x: 22, y: y, width: 80, height: 20))
        let friends = app.crowd.friends.filter { !$0.isBall && $0.spec.kind != "gift" }
        text(friends.isEmpty ? "None yet. Build one!" : "Click one here to dress it. Click it on screen to play.", 11, .regular,
             NSRect(x: 92, y: y + 3, width: 400, height: 16), 0.65)
        y += 24
        for (i, f) in friends.enumerated() {
            let frame = NSRect(x: 18 + CGFloat(i) * 34.5, y: y, width: 33, height: 46)
            let whole = FriendArt.render(f.spec, scale: 2)
            let close = FriendArt.trimmed(whole)?.image ?? whole          // cut to the friend, so it is easy to see
            let tile = Tile(frame: frame, image: close, title: "", selected: false) { [weak self, weak f] in
                if let self, let f { self.app.dress(f) }
            }
            tile.setAccessibilityLabel("Dress \(f.spec.kind)")
            body.addSubview(tile)
        }
        y += 52
        body.addSubview(pillButton("＋ Build a friend", NSRect(x: 18, y: y, width: 170, height: 30), tint: NSColor(hex: 0x2F6BD8), target: self, action: #selector(build_)))
        body.addSubview(pillButton("Surprise one", NSRect(x: 192, y: y, width: 108, height: 30), target: self, action: #selector(addRandom)))
        body.addSubview(pillButton("Say hi 👋", NSRect(x: 304, y: y, width: 94, height: 30), target: self, action: #selector(hi)))
        body.addSubview(pillButton("Remove all", NSRect(x: 402, y: y, width: 102, height: 30), target: self, action: #selector(removeFriends)))
        y += 36
        body.addSubview(pillButton("❄️ Snowball fight", NSRect(x: 18, y: y, width: 170, height: 30), target: self, action: #selector(fight)))
        body.addSubview(pillButton("Yeti visit", NSRect(x: 192, y: y, width: 150, height: 30), target: self, action: #selector(yeti)))
        body.addSubview(pillButton("🎅 Santa", NSRect(x: 346, y: y, width: 158, height: 30), target: self, action: #selector(santa)))
        y += 36

        body.addSubview(pillButton("Surprise me", NSRect(x: 18, y: y, width: 118, height: 30), target: self, action: #selector(surprise)))
        body.addSubview(pillButton("Shake off piles", NSRect(x: 140, y: y, width: 128, height: 30), target: self, action: #selector(shake)))
        body.addSubview(pillButton("Reset", NSRect(x: 272, y: y, width: 86, height: 30), target: self, action: #selector(reset)))
        body.addSubview(pillButton("Quit Hushfall", NSRect(x: W - 158, y: y, width: 140, height: 30), tint: NSColor(hex: 0xB3263A), target: self, action: #selector(quit)))
    }

    @objc private func slid(_ s: NSSlider) {
        let v = s.doubleValue
        app.change { st in
            switch s.tag {
            case 0: st.amount = v
            case 1: st.wind = abs(v) < 0.06 ? 0 : v
            case 2: st.size = v
            case 3: st.speed = v
            default: st.depth = v
            }
        }
    }

    @objc private func switched(_ s: NSSwitch) {
        let on = s.state == .on
        if s.tag == 8 {
            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
            catch {
                let a = NSAlert()
                a.messageText = "macOS did not accept the login setting"
                a.informativeText = "\(error.localizedDescription)\nYou can add Hushfall yourself in System Settings › General › Login Items."
                a.runModal()
            }
            refresh(); return
        }
        app.change { st in
            switch s.tag {
            case 0: st.falling = on
            case 1: st.piles = on
            case 2: st.lights = on
            case 3: st.glow = on
            case 4: st.visitors = on
            case 9: st.peekOver = on
            case 10: st.mainScreenOnly = on
            case 5: st.grab = on
            case 6: st.ecoOnBattery = on
            default: st.showDockIcon = on
            }
        }
    }

    @objc private func modePicked(_ c: NSSegmentedControl) {
        let follow = c.selectedSegment == 0, shown = app.live.theme
        app.change { s in s.followDay = follow; if !follow { s.theme = shown } }     // keep what is on screen
    }
    @objc private func planned(_ p: NSPopUpButton) {
        let id = p.indexOfSelectedItem == 0 ? "auto" : Theme.all[p.indexOfSelectedItem - 1].id
        let part = p.tag
        app.change { s in
            while s.dayPlan.count < DayPlan.parts.count { s.dayPlan.append("auto") }
            s.dayPlan[part] = id
        }
    }
    @objc private func placed(_ c: NSSegmentedControl) {
        let id = ["behind", "front", "everywhere"][c.selectedSegment]
        app.change { $0.placement = id }
    }
    @objc private func build_() { app.buildFriend() }
    @objc private func hi() { app.sayHi() }
    @objc private func fight() { app.snowFight() }
    @objc private func yeti() { app.yeti() }
    @objc private func santa() { app.santa() }
    @objc private func addRandom() { app.addRandomFriend() }
    @objc private func removeFriends() { app.crowd.removeAll() }
    @objc private func pause() { app.togglePause() }
    @objc private func surprise() { app.surprise() }
    @objc private func shake() { app.shakePiles() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func reset() {
        app.change { s in
            let keep = s
            s = Settings()
            s.mainScreenOnly = keep.mainScreenOnly
            s.theme = keep.theme; s.friends = keep.friends; s.showDockIcon = keep.showDockIcon
            s.placement = keep.placement; s.followDay = keep.followDay; s.dayPlan = keep.dayPlan; s.peekOver = keep.peekOver
        }
    }
}
