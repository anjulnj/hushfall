// App.swift: starts everything, owns the settings, the menu bar item, the shortcuts and the timers.
import AppKit
import Carbon.HIToolbox
import ApplicationServices
import IOKit.ps

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var settings: Settings
    private(set) var paused = false
    private(set) var live = Settings()            // your settings with "Follow the day" applied
    private var sky: UInt32?
    private var moodChecked = Date.distantPast
    private(set) lazy var crowd = FriendCrowd(theme: Theme.named(live.theme))
    private let store: UserDefaults
    private let saves: Bool                       // false while testing, so real settings stay untouched
    private var overlays: [Overlay] = []
    private let scanner = SurfaceScanner()
    private let grabs = GrabStrips()
    private lazy var panel = ControlPanel(app: self)
    private lazy var wardrobe = Wardrobe { [unowned self] in Theme.named(self.live.theme) }
    private var status: NSStatusItem?
    private var tick: Timer?
    private var visitTimer: Timer?
    private var monitors: [Any] = []
    private var hotKeys: [EventHotKeyRef?] = []
    private(set) var hotKeyResults: [OSStatus] = []
    private var interval = 0.0
    private var fastUntil = Date.distantPast
    private var lastGrow = Date()
    private var asleep = false
    private var lastLook: TimeInterval = 0
    private var lastPoint = CGPoint.zero
    private var lastEyes: TimeInterval = 0
    private var lastStir = Date().timeIntervalSinceReferenceDate
    private var nextAmbient = Date().addingTimeInterval(12)

    init(settings: Settings? = nil, saves: Bool = true) {
        self.store = .standard
        self.saves = saves
        self.settings = settings ?? Settings.load()
        super.init()
        readMood()
    }

    private func readMood() {
        live = settings
        sky = nil
        guard settings.followDay else { return }
        let m = DayPlan.mood(at: Date(), plan: settings.dayPlan)
        live.theme = Theme.named(m.theme).id
        live.amount = settings.amount * m.amount
        sky = m.sky
    }

    /// Puts the newest settings (or time of day) on screen.
    private func show(replacing old: Settings, oldSky: UInt32?) {
        guard live != old || sky != oldSky else { return }
        overlays.forEach { $0.update(settings: live, eco: eco, sky: sky) }
        if live.theme != old.theme {
            crowd.setTheme(Theme.named(live.theme))
            Art.forgetAll()
            updateStatusTitle()
            scheduleVisitor(after: 8)
        }
    }

    static let showRequest = Notification.Name("app.hushfall.showControls")

    // MARK: Start and stop

    /// macOS only lets an app draw over full-screen apps when it has no Dock icon.
    private func applyDockPolicy() {
        NSApp.setActivationPolicy(settings.showDockIcon && settings.placement != "everywhere" ? .regular : .accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        placement = settings.placement
        applyDockPolicy()
        buildMainMenu()
        // a second copy that was opened asks this one to show itself, then closes
        DistributedNotificationCenter.default().addObserver(forName: AppDelegate.showRequest, object: nil, queue: .main) { [weak self] _ in
            self?.panel.show()
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu(); menu.delegate = self
        item.menu = menu
        status = item
        updateStatusTitle()

        crowd.onDress = { [unowned self] f in dress(f) }
        crowd.onChange = { [unowned self] in saveFriends(); panel.refresh() }
        crowd.onRemove = { [unowned self] f in if wardrobe.friend === f { wardrobe.close() } }
        wardrobe.onChange = { [unowned self] in saveFriends() }
        wardrobe.onRemove = { [unowned self] f in crowd.remove(f) }
        grabs.crowd = crowd
        crowd.onBurst = { [unowned self] p in overlays.forEach { $0.burst(at: p) } }
        crowd.onTrail = { [unowned self] p in overlays.forEach { $0.trail(at: p) } }
        grabs.onScoop = { [unowned self] ledge, point in
            overlays.forEach { $0.carve(ledge: ledge, atScreenX: point.x) }
            return crowd.add(FriendSpec(kind: "ball"), at: CGPoint(x: point.x, y: point.y - 10), balls: 1)
        }

        buildOverlays()
        startTimers()
        crowd.restore(settings.friends)
        watchSystem()
        registerHotKeys()
        if saves && !store.bool(forKey: "seenWelcome") {      // first start: show the controls
            store.set(true, forKey: "seenWelcome")
            panel.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.show(); return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { saveFriends() }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let m = NSMenu()
        m.addItem(ActionItem(paused ? "Resume" : "Pause") { [unowned self] in togglePause() })
        m.addItem(ActionItem("Controls…") { [unowned self] in panel.show() })
        return m
    }

    // MARK: Overlays and timers

    /// Fewer flakes on battery (half) and in Low Power Mode.
    private var eco: Float {
        guard settings.ecoOnBattery else { return 1 }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return 0.45 }
        return onBattery ? 0.55 : 1
    }
    private var onBattery = AppDelegate.readBattery()
    private static func readBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let kind = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return kind as String == kIOPSBatteryPowerValue
    }

    private func buildOverlays() {
        overlays.forEach { $0.close() }
        overlays = []
        guard !paused, !asleep else { return }
        let screens = settings.mainScreenOnly ? Array(NSScreen.screens.prefix(1)) : NSScreen.screens
        overlays = screens.map { Overlay(screen: $0, settings: live, eco: eco, sky: sky) }
        for o in overlays {
            o.onRolled = { [weak self] point in
                guard let self, settings.grab, crowd.friends.filter({ $0.isBall }).count < 6 else { return }
                if let ball = crowd.add(FriendSpec(kind: "ball"), at: point, balls: 1, ballSize: 26) { crowd.drop(ball) }
            }
        }
        refreshSurfaces()
    }

    private func refreshSurfaces() {
        let ledges = scanner.scan()
        overlays.forEach { $0.apply(ledges) }
        crowd.follow(ledges)
        grabs.show(overlays.flatMap { $0.grabAreas() })
    }

    /// Looks at the windows twice a second, and 20 times a second only while the mouse is dragging.
    private func setInterval(_ seconds: Double) {
        if interval == seconds && tick != nil { return }
        interval = seconds
        tick?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in self?.step() }
        t.tolerance = seconds * 0.2
        RunLoop.main.add(t, forMode: .common)
        tick = t
    }

    private func step() {
        refreshSurfaces()
        let now = Date()
        let dt = now.timeIntervalSince(lastGrow)
        if dt >= 0.5 { overlays.forEach { $0.grow(seconds: min(dt, 2)) }; lastGrow = now }
        if now.timeIntervalSince(moodChecked) > 60 {          // has the part of the day changed?
            moodChecked = now
            let old = live, oldSky = sky, oldBattery = onBattery
            readMood()
            show(replacing: old, oldSky: oldSky)
            onBattery = AppDelegate.readBattery()
            if oldBattery != onBattery { overlays.forEach { $0.update(settings: live, eco: eco, sky: sky) } }
            if old.theme != live.theme { panel.refresh() }
        }
        if now > nextAmbient {                      // lightning or a meteor, on the scenes that have them
            nextAmbient = now.addingTimeInterval(.random(in: 18...50))
            overlays.randomElement()?.ambient()
        }
        if now.timeIntervalSinceReferenceDate - lastStir > 2.5 && NSEvent.pressedMouseButtons == 0 {
            overlays.forEach { $0.gatherFireflies(at: NSEvent.mouseLocation) }
        }
        if interval < 0.5 && now > fastUntil && NSEvent.pressedMouseButtons == 0 { setInterval(0.5) }
    }

    private func startTimers() {
        guard !paused, !asleep else { return }
        lastGrow = Date()
        interval = 0
        setInterval(0.5)
        scheduleVisitor(after: 20)
        if monitors.isEmpty {
            // the pointer pushes the snow, and friends watch it (30 times a second at most)
            if let m = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] e in
                guard let self else { return }
                pointerMoved(NSEvent.mouseLocation, at: e.timestamp)
            }) { monitors.append(m) }
            if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp], handler: { [weak self] e in
                guard let self else { return }
                fastUntil = Date().addingTimeInterval(e.type == .leftMouseUp ? 0.6 : 0.3)
                if !paused && !asleep { setInterval(1.0 / 60) }
            }) { monitors.append(m) }
        }
    }

    func pointerMoved(_ point: CGPoint, at time: TimeInterval) {
        let dt = time - lastLook
        guard dt > 0.015 else { return }
        if dt < 0.2 {
            let v = CGVector(dx: (point.x - lastPoint.x) / dt, dy: (point.y - lastPoint.y) / dt)
            overlays.forEach { $0.brush(at: point, velocity: v) }
        }
        lastLook = time; lastPoint = point
        lastStir = Date().timeIntervalSinceReferenceDate
        overlays.forEach { $0.scatterFireflies() }
        if time - lastEyes > 0.05 { lastEyes = time; crowd.look(at: point) }
    }

    private func stopTimers() {
        tick?.invalidate(); tick = nil
        visitTimer?.invalidate(); visitTimer = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }

    private func scheduleVisitor(after seconds: Double) {
        visitTimer?.invalidate(); visitTimer = nil
        guard settings.visitors else { return }
        visitTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.callVisitor()
            self?.scheduleVisitor(after: .random(in: 60...150))
        }
        visitTimer?.tolerance = 5
    }

    private func watchSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.sleeping(true) }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.sleeping(false) }
        // Changing desktop is not "the window closed", so rebuild without showers of snow.
        ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            overlays.forEach { $0.clearPiles() }
            refreshSurfaces()
        }
        // A locked screen shows nothing, so stop all work until it is unlocked.
        let lock = DistributedNotificationCenter.default()
        lock.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.sleeping(true) }
        lock.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.sleeping(false) }
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.buildOverlays() }
        nc.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.overlays.forEach { $0.update(settings: self.live, eco: self.eco, sky: self.sky) }
        }
    }

    private func sleeping(_ yes: Bool) {
        guard asleep != yes else { return }
        asleep = yes
        if yes {
            stopTimers(); buildOverlays(); grabs.hide(); crowd.setVisible(false)
        } else if !paused {
            crowd.setVisible(true); buildOverlays(); startTimers()
        }
    }

    // MARK: Things the menu and the control window can do

    /// Every settings change goes through here: save, then update what is on screen.
    func change(_ edit: (inout Settings) -> Void) {
        let old = settings, oldLive = live, oldSky = sky
        edit(&settings)
        guard settings != old else { return }
        if saves { settings.save(store) }
        readMood()
        show(replacing: oldLive, oldSky: oldSky)
        if settings.visitors != old.visitors { scheduleVisitor(after: 4) }
        if settings.mainScreenOnly != old.mainScreenOnly { grabs.reset(); buildOverlays() }
        if settings.ecoOnBattery != old.ecoOnBattery { overlays.forEach { $0.update(settings: live, eco: eco, sky: sky) } }
        if settings.showDockIcon != old.showDockIcon || settings.placement != old.placement {
            applyDockPolicy()
            if settings.placement != old.placement {
                placement = settings.placement
                wardrobe.close(); grabs.reset(); crowd.updateSpaces(); buildOverlays()
            }
            DispatchQueue.main.async { [weak self] in self?.panel.show() }
        }
        if !paused && !asleep { refreshSurfaces() }
        panel.refresh()
    }

    /// Choosing a scene by hand switches "Follow the day" off.
    func pick(theme id: String) { change { $0.theme = id; $0.followDay = false } }

    private func saveFriends() {
        settings.friends = crowd.saved
        if saves { settings.save(store) }
    }

    func togglePause() {
        paused.toggle()
        if paused {
            stopTimers(); buildOverlays(); grabs.hide(); wardrobe.close(); crowd.setVisible(false)
        } else {
            crowd.setVisible(true); buildOverlays(); startTimers()
        }
        updateStatusTitle()
        panel.refresh()
    }

    func dress(_ f: Friend) {
        wardrobe.open(for: f, beside: panel.window?.isVisible == true ? panel.window?.frame : nil)
    }

    /// A new friend arrives and the building window opens, so you can choose who it is and what it wears.
    func buildFriend() {
        if paused { togglePause() }
        guard let f = crowd.spawn(FriendSpec(kind: Theme.named(live.theme).friend)) else { NSSound.beep(); return }
        dress(f)
        saveFriends(); panel.refresh()
    }

    private func randomSpec(_ kind: String, dressed: Bool) -> FriendSpec {
        var s = FriendSpec(kind: kind)
        if dressed || Bool.random() { s.hat = FriendArt.hats.randomElement()!.id }
        if dressed { s.face = Bool.random() ? "none" : FriendArt.faces.randomElement()!.id }
        s.neck = dressed ? FriendArt.necks.randomElement()!.id : (kind == "snowman" ? "redscarf" : "none")
        if dressed && Int.random(in: 0..<3) == 0 { s.tint = Int.random(in: 0..<FriendArt.tints.count) }
        return s
    }

    /// Asked for by you, so it comes in front of everything for a moment.
    func sayHi() {
        if paused { togglePause() }
        let who = crowd.friends.isEmpty || Bool.random() ? Theme.named(live.theme).friend : FriendArt.kinds.randomElement()!.id
        crowd.peek(randomSpec(who, dressed: false), overWindows: true)
    }

    func addRandomFriend() {
        if paused { togglePause() }
        if crowd.spawn(randomSpec(FriendArt.kinds.randomElement()!.id, dressed: true)) == nil { NSSound.beep() }
        saveFriends(); panel.refresh()
    }

    func surprise() {
        let others = Theme.all.filter { $0.id != live.theme }
        change { s in
            s.followDay = false
            s.theme = others.randomElement()!.id
            s.wind = Double.random(in: -0.5...0.5)
            s.lights = Bool.random()
            s.falling = true
        }
    }

    /// Now and then something happens by itself: somebody peeks in, the plow drives by, Santa flies over,
    /// the yeti comes for a snowman, or two friends start a snowball fight.
    func callVisitor() {
        guard !paused, !asleep else { return }
        let theme = Theme.named(live.theme)
        let wintry = theme.id == "snow" || theme.id == "christmas"
        let players = crowd.friends.filter { !$0.isBall }
        var options = ["peek", "peek", "peek"]
        if theme.id == "snow" { options += ["plow", "plow"] }
        if theme.id == "christmas" { options += ["santa", "santa"] }
        if wintry && players.contains(where: { $0.spec.kind == "snowman" }) { options.append("yeti") }
        if wintry && players.count >= 2 { options.append("fight") }
        switch options.randomElement()! {
        case "plow": overlays.randomElement()?.sendPlow()
        case "santa": santa(over: settings.peekOver)
        case "yeti": crowd.yetiRaid(over: settings.peekOver)
        case "fight": crowd.snowFight(over: settings.peekOver)
        default: crowd.peek(randomSpec(theme.friend, dressed: false), overWindows: settings.peekOver)
        }
    }

    // The same events when you ask for them yourself: those come in front, so you can watch.
    func santa(over: Bool = true) {
        if paused { togglePause() }
        overlays.first?.sendSanta(over: over || settings.placement != "behind") { [weak self] point in
            self?.crowd.dropPresent(at: point, over: over)
        }
    }
    func snowFight() {
        if paused { togglePause() }
        if !crowd.snowFight() { NSSound.beep() }
    }
    func yeti() {
        if paused { togglePause() }
        if crowd.yetiRaid() == nil { NSSound.beep() }
    }

    func shakePiles() { overlays.forEach { $0.emptyPiles() } }

    func showControls() { panel.show() }

    // used by the tests
    var controlView: NSView? { panel.window?.contentView }
    func openWardrobe(for f: Friend) -> NSView? { dress(f); return wardrobe.contentView }
    var wardrobeIsOpen: Bool { wardrobe.contentView != nil }
    func closeWardrobe() { wardrobe.close() }

    // MARK: Menus

    private func updateStatusTitle() {
        let t = Theme.named(live.theme)
        status?.button?.title = paused ? "⏸ Hushfall" : "\(t.icon) Hushfall"
        status?.button?.setAccessibilityLabel("Hushfall menu")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(ActionItem("Controls…", key: ",") { [unowned self] in panel.show() })
        menu.addItem(ActionItem(paused ? "Resume   ⌃⌥⌘S" : "Pause   ⌃⌥⌘S") { [unowned self] in togglePause() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Follow the day", checked: settings.followDay) { [unowned self] in change { $0.followDay.toggle() } })
        let themes = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
        themes.submenu = NSMenu()
        for t in Theme.all {
            themes.submenu?.addItem(ActionItem("\(t.icon)  \(t.name)", checked: t.id == live.theme) { [unowned self] in pick(theme: t.id) })
        }
        menu.addItem(themes)
        menu.addItem(.separator())
        menu.addItem(ActionItem("Build a friend…") { [unowned self] in buildFriend() })
        menu.addItem(ActionItem("Surprise friend") { [unowned self] in addRandomFriend() })
        menu.addItem(ActionItem("Say hi") { [unowned self] in sayHi() })
        menu.addItem(ActionItem("Snowball fight") { [unowned self] in snowFight() })
        menu.addItem(ActionItem("Yeti visit") { [unowned self] in yeti() })
        menu.addItem(ActionItem("Santa flies over") { [unowned self] in santa() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Weather falling", checked: settings.falling) { [unowned self] in change { $0.falling.toggle() } })
        menu.addItem(ActionItem("Piles on windows", checked: settings.piles) { [unowned self] in change { $0.piles.toggle() } })
        menu.addItem(ActionItem("Fairy lights", checked: settings.lights) { [unowned self] in change { $0.lights.toggle() } })
        let places = NSMenuItem(title: "Where it shows", action: nil, keyEquivalent: "")
        places.submenu = NSMenu()
        for (id, name) in [("behind", "Behind my windows"), ("front", "In front"), ("everywhere", "In front, full screen too")] {
            places.submenu?.addItem(ActionItem(name, checked: settings.placement == id) { [unowned self] in change { $0.placement = id } })
        }
        menu.addItem(places)
        if !AXIsProcessTrusted() {
            menu.addItem(ActionItem("Exact Dock shape…") {
                // macOS shows its own question; nothing is switched on without you.
                _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            })
        }
        menu.addItem(ActionItem("Shake off piles") { [unowned self] in shakePiles() })
        menu.addItem(ActionItem("Slow motion (to judge the movement)", checked: Motes.slow < 1) { [unowned self] in
            Motes.slow = Motes.slow < 1 ? 1 : 0.25
            crowd.setPace(Float(Motes.slow))
        })
        menu.addItem(.separator())
        // the app itself never goes online: this opens the download page in your browser
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        menu.addItem(ActionItem("Check for updates…  (you have \(version))") {
            if let page = URL(string: "https://github.com/anjulnj/hushfall/releases/latest") { NSWorkspace.shared.open(page) }
        })
        menu.addItem(ActionItem("Quit Hushfall   ⌃⌥⌘Q") { NSApp.terminate(nil) })
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu()
        app.addItem(ActionItem("Controls…", key: ",") { [unowned self] in panel.show() })
        app.addItem(.separator())
        app.addItem(NSMenuItem(title: "Quit Hushfall", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = app
        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: "Window")
        win.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        win.addItem(NSMenuItem(title: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        winItem.submenu = win
        NSApp.mainMenu = main
    }

    // MARK: Keyboard shortcuts that work everywhere (they need no permission)

    private func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, ctx in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let app = Unmanaged<AppDelegate>.fromOpaque(ctx!).takeUnretainedValue()
            DispatchQueue.main.async { if id.id == 1 { app.togglePause() } else { NSApp.terminate(nil) } }
            return noErr
        }, 1, &spec, me, nil)
        for (n, key) in [(UInt32(1), kVK_ANSI_S), (2, kVK_ANSI_Q)] {
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: OSType(0x534E4F57), id: n),
                                             GetApplicationEventTarget(), 0, &ref)
            hotKeyResults.append(result)
            hotKeys.append(ref)
        }
    }
}
