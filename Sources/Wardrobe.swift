// Wardrobe.swift: the dress-up window that opens when a friend is clicked.
// It is built when opened and thrown away when closed, to keep memory low.
// Used by: App.swift.
import AppKit

/// A square picture button with a name under it.
final class Tile: NSView {
    private let action: () -> Void
    private let selected: Bool

    init(frame: NSRect, image: CGImage?, title: String, selected: Bool, colours: (NSColor, NSColor)? = nil,
         emoji: String? = nil, action: @escaping () -> Void) {
        self.action = action
        self.selected = selected
        super.init(frame: frame)
        wantsLayer = true
        guard let layer else { return }
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.borderWidth = selected ? 2 : 0.5
        layer.borderColor = (selected ? NSColor(hex: 0x7CC4FF) : NSColor(white: 1, alpha: 0.14)).cgColor
        layer.masksToBounds = true
        if let colours {
            let g = CAGradientLayer()
            g.frame = bounds
            g.colors = [colours.1.cgColor, colours.0.cgColor]
            layer.addSublayer(g)
        } else {
            layer.backgroundColor = NSColor(white: 1, alpha: selected ? 0.16 : 0.07).cgColor
        }
        if let image {
            // without a name under it the picture may use the whole tile
            let v = NSImageView(frame: title.isEmpty ? NSRect(x: 1, y: 2, width: frame.width - 2, height: frame.height - 4)
                                                     : NSRect(x: 4, y: 17, width: frame.width - 8, height: frame.height - 20))
            v.image = NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2))
            v.imageScaling = .scaleProportionallyUpOrDown
            addSubview(v)
        }
        if let emoji {
            let e = NSTextField(labelWithString: emoji)
            e.font = .systemFont(ofSize: frame.height * 0.36)
            e.alignment = .center
            e.frame = NSRect(x: 0, y: frame.height * 0.36, width: frame.width, height: frame.height * 0.52)
            addSubview(e)
        }
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 10.5, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.frame = NSRect(x: 2, y: 3, width: frame.width - 4, height: 15)
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title + (selected ? ", selected" : ""))
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { layer?.opacity = 0.6 }
    override func mouseUp(with event: NSEvent) {
        layer?.opacity = 1
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func accessibilityPerformPress() -> Bool { action(); return true }
}

/// A dark, blurred background like the system's own pop-up panels.
func glassView(_ size: NSSize, radius: CGFloat = 18) -> NSVisualEffectView {
    let v = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
    v.material = .hudWindow
    v.blendingMode = .behindWindow
    v.state = .active
    v.appearance = NSAppearance(named: .darkAqua)
    v.wantsLayer = true
    v.layer?.cornerRadius = radius
    v.layer?.cornerCurve = .continuous
    v.layer?.masksToBounds = true
    return v
}

func pillButton(_ title: String, _ frame: NSRect, tint: NSColor? = nil, target: AnyObject, action: Selector) -> NSButton {
    let b = NSButton(title: title, target: target, action: action)
    b.frame = frame
    b.bezelStyle = .rounded
    b.controlSize = .regular
    if let tint { b.bezelColor = tint }
    return b
}

final class Wardrobe: NSObject {
    static let size = NSSize(width: 420, height: 452)
    private var panel: NSPanel?
    private(set) weak var friend: Friend?
    private var tab = 0
    private var content = NSView()
    private let theme: () -> Theme
    var onChange: (() -> Void)?
    var onRemove: ((Friend) -> Void)?

    init(theme: @escaping () -> Theme) { self.theme = theme }
    var contentView: NSView? { panel?.contentView }

    /// Opens next to `beside` (the control window) if there is room, otherwise next to the friend.
    func open(for f: Friend, beside: NSRect? = nil) {
        close()
        friend = f
        f.spotlight = true
        let screen = f.window.screen ?? NSScreen.main!
        let anchor = beside ?? f.window.frame
        var x = anchor.maxX + 8
        if x + Wardrobe.size.width > screen.visibleFrame.maxX { x = anchor.minX - Wardrobe.size.width - 8 }
        x = max(screen.visibleFrame.minX + 8, x)
        let y = min(max(anchor.minY, screen.visibleFrame.minY + 8), screen.visibleFrame.maxY - Wardrobe.size.height - 8)
        let p = floatingPanel(NSRect(origin: NSPoint(x: x, y: y), size: Wardrobe.size), level: 4)
        p.hasShadow = true
        p.contentView = glassView(Wardrobe.size)
        panel = p
        build()
        p.orderFrontRegardless()
    }

    func close() { friend?.spotlight = false; panel?.orderOut(nil); panel?.contentView = nil; panel = nil; friend = nil }

    private func build() {
        guard let panel, let root = panel.contentView, let f = friend else { return }
        content.removeFromSuperview()
        content = NSView(frame: root.bounds)
        root.addSubview(content)
        let W = Wardrobe.size.width, H = Wardrobe.size.height

        let title = NSTextField(labelWithString: "Build your friend")
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        title.frame = NSRect(x: 18, y: H - 36, width: 220, height: 22)
        content.addSubview(title)
        content.addSubview(pillButton("✕", NSRect(x: W - 50, y: H - 40, width: 36, height: 28), target: self, action: #selector(closeTapped)))
        content.addSubview(pillButton("Surprise", NSRect(x: W - 134, y: H - 40, width: 82, height: 28), target: self, action: #selector(surprise)))

        let isTree = f.spec.kind == "tree"
        let tabs = NSSegmentedControl(labels: ["Hat", "Face", "Neck", isTree ? "Decorate" : "Clothes", "Hold", "Colour", "Who"],
                                      trackingMode: .selectOne, target: self, action: #selector(tabbed(_:)))
        tabs.selectedSegment = tab
        tabs.frame = NSRect(x: 16, y: H - 74, width: W - 32, height: 26)
        content.addSubview(tabs)

        let options: [(String, String, FriendSpec)] = {
            var base = f.spec
            switch tab {
            case 0: return FriendArt.hats.map { base.hat = $0.id; return ($0.id, $0.name, base) }
            case 1: return FriendArt.faces.map { base.face = $0.id; return ($0.id, $0.name, base) }
            case 2: return FriendArt.necks.map { base.neck = $0.id; return ($0.id, $0.name, base) }
            case 3 where isTree:               // decorations add up: click again to take one off
                return FriendArt.decorations.map { d in
                    var v = f.spec
                    if v.decor.contains(d.id) { v.decor.removeAll { $0 == d.id } } else { v.decor.append(d.id) }
                    return (d.id, d.name, v)
                }
            case 3: return FriendArt.outfits.map { base.clothes = $0.id; return ($0.id, $0.name, base) }
            case 4: return FriendArt.helds.map { base.held = $0.id; return ($0.id, $0.name, base) }
            case 5: return FriendArt.tints.enumerated().map { base.tint = $0.offset; return (String($0.offset), $0.element.name, base) }
            default: return FriendArt.kinds.map { base.kind = $0.id; return ($0.id, $0.name, base) }
            }
        }()
        let current = [f.spec.hat, f.spec.face, f.spec.neck, f.spec.clothes, f.spec.held, String(f.spec.tint), f.spec.kind][tab]
        let cols = 4, tw: CGFloat = 92, th: CGFloat = 76, gap: CGFloat = 6
        for (i, o) in options.enumerated() {
            let frame = NSRect(x: 17 + CGFloat(i % cols) * (tw + gap), y: H - 86 - th - CGFloat(i / cols) * (th + gap), width: tw, height: th)
            // a decoration is "on" if the tree has it; its picture then shows the tree as it is
            let on = tab == 3 && isTree ? f.spec.decor.contains(o.0) : o.0 == current
            var shown = o.2
            if tab == 3 && isTree { shown.decor = [o.0] }
            // cut off the empty sky above the head, so the friend fills the button
            let whole = FriendArt.render(shown, scale: 2)
            let tall = min(FriendArt.canvas.height, FriendArt.anchors(shown.kind).top + 40)
            let near = whole.cropping(to: CGRect(x: 20, y: CGFloat(whole.height) - tall * 2, width: 200, height: tall * 2)) ?? whole
            content.addSubview(Tile(frame: frame, image: near, title: o.1, selected: on) { [weak self] in
                self?.wear(o.2)
            })
        }

        content.addSubview(pillButton("Share…", NSRect(x: 14, y: 12, width: 110, height: 30), tint: NSColor(hex: 0x1E9E5A), target: self, action: #selector(share(_:))))
        content.addSubview(pillButton("Save picture", NSRect(x: 128, y: 12, width: 118, height: 30), target: self, action: #selector(save)))
        content.addSubview(pillButton("Goodbye", NSRect(x: W - 118, y: 12, width: 104, height: 30), target: self, action: #selector(goodbye)))
    }

    private func wear(_ spec: FriendSpec) {
        guard let f = friend else { return }
        f.spec = spec
        f.redraw(theme: theme())
        f.hop()
        onChange?()
        build()
    }

    @objc private func tabbed(_ s: NSSegmentedControl) { tab = s.selectedSegment; build() }
    @objc private func closeTapped() { close() }
    @objc private func goodbye() { if let f = friend { close(); onRemove?(f) } }

    @objc private func surprise() {
        guard var s = friend?.spec else { return }
        s.hat = FriendArt.hats.randomElement()!.id
        s.face = FriendArt.faces.randomElement()!.id
        s.neck = FriendArt.necks.randomElement()!.id
        s.tint = Bool.random() ? 0 : Int.random(in: 0..<FriendArt.tints.count)
        s.clothes = FriendArt.outfits.randomElement()!.id
        s.held = FriendArt.helds.randomElement()!.id
        if s.kind == "tree" { s.decor = FriendArt.decorations.map { $0.id }.filter { _ in Bool.random() } }
        wear(s)
    }

    /// A postcard of the friend on the theme's colours.
    static func postcard(_ spec: FriendSpec, theme: Theme) -> CGImage {
        let art = FriendArt.render(spec, scale: 6)
        return makeImage(540, 675) { ctx in
            let r = NSRect(x: 0, y: 0, width: 540, height: 675)
            NSGradient(starting: NSColor(hex: theme.card.1), ending: NSColor(hex: theme.card.0))!.draw(in: r, angle: 90)
            var rng = SeededRandom(seed: 5)
            for _ in 0..<70 {
                let f = theme.flakes[0]
                let img = Art.image(f.image)
                let s = 0.5 + rng.unit()
                ctx.setAlpha(0.35 + 0.5 * rng.unit())
                ctx.draw(img, in: CGRect(x: rng.unit() * 540, y: rng.unit() * 675, width: CGFloat(img.width) / 2 * s, height: CGFloat(img.height) / 2 * s))
            }
            ctx.setAlpha(1)
            NSColor(hex: theme.pileTop).setFill()
            NSBezierPath(ovalIn: NSRect(x: -120, y: -150, width: 780, height: 260)).fill()
            ctx.draw(art, in: CGRect(x: 60, y: 70, width: 420, height: 595))
        }
    }

    private func picture() -> URL? {
        guard let f = friend else { return nil }
        let dir = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Hushfall")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = dir.appendingPathComponent("\(f.spec.kind)_\(fmt.string(from: Date())).png")
        do { try writePNG(Wardrobe.postcard(f.spec, theme: theme()), to: url) } catch { NSSound.beep(); return nil }
        return url
    }

    @objc private func save() {
        if let u = picture() { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    }

    /// Opens the Mac's own share menu; nothing is sent until you choose where.
    @objc private func share(_ sender: NSButton) {
        guard let u = picture() else { return }
        NSSharingServicePicker(items: [u]).show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY)
    }
}
