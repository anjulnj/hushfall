// Surfaces.swift: where things can land: the top edges of open windows, the Dock and the screen bottom.
// Only window positions are read (no titles, no screen contents), so macOS asks for no permission.
// Used by: App.swift (polling), Overlay.swift (piles), Friends.swift (perching).
import AppKit
import ApplicationServices

struct Ledge: Equatable {
    static let floorBase = -1000      // floor of screen n has id floorBase - n
    static let dockID = -2

    var id: Int                       // window number, or one of the two above
    var rect: CGRect                  // in screen coordinates (y upwards); its top is the ledge
    var spans: [Span]                 // the parts of the top edge that are not covered by something in front
    var top: CGFloat { rect.maxY }
    var isFloor: Bool { id <= Ledge.floorBase }
    func holds(_ x: CGFloat) -> Bool { spans.contains { x >= $0.lo && x <= $0.hi } }
}

struct RawWindow {
    var id: Int
    var rect: CGRect                  // screen coordinates, y upwards
    var layer: Int
}

/// Turns the front-to-back window list into ledges. Pure, so it is tested without a screen.
func windowLedges(_ windows: [RawWindow], screens: [(frame: CGRect, visible: CGRect)]) -> [Ledge] {
    var out: [Ledge] = []
    var inFront: [CGRect] = []
    for w in windows {
        defer { inFront.append(w.rect) }
        guard w.layer == 0, w.rect.width >= 140, w.rect.height >= 80 else { continue }
        let mid = CGPoint(x: w.rect.midX, y: w.rect.maxY - 1)
        guard let s = screens.first(where: { $0.frame.contains(mid) }) else { continue }
        // A window touching the menu bar has no room for snow, and a big working window is left alone.
        var spans: [Span] = []
        let shown = w.rect.intersection(s.visible)
        let big = shown.width * shown.height > 0.7 * s.visible.width * s.visible.height
        if w.rect.maxY < s.visible.maxY - 8 && !big {
            let base = Span(lo: max(w.rect.minX + 6, s.frame.minX), hi: min(w.rect.maxX - 6, s.frame.maxX))
            if base.width > 12 {
                // anything in front that reaches into the strip where the pile would sit
                let cuts = inFront.filter { $0.minY < w.rect.maxY + 40 && $0.maxY > w.rect.maxY - 4 }
                    .map { Span(lo: $0.minX, hi: $0.maxX) }
                spans = subtractSpans(base, cuts)
            }
        }
        out.append(Ledge(id: w.id, rect: w.rect, spans: spans))
    }
    return out
}

final class SurfaceScanner {
    private var dockCache: CGRect?
    private var dockStamp = Date.distantPast
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    func scan() -> [Ledge] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        let H = primary.frame.height
        var raws: [RawWindow] = []
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        if let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] {
            for info in list {
                guard let layer = info[kCGWindowLayer as String] as? Int, layer >= 0, layer < 20,
                      let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != ownPID,
                      let num = info[kCGWindowNumber as String] as? Int,
                      let b = info[kCGWindowBounds as String] as? NSDictionary,
                      let r = CGRect(dictionaryRepresentation: b),
                      (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 else { continue }
                raws.append(RawWindow(id: num, rect: cocoaRect(fromQuartz: r, primaryHeight: H), layer: layer))
            }
        }
        var ledges: [Ledge] = []
        if let d = dockRect() {
            ledges.append(Ledge(id: Ledge.dockID, rect: d, spans: [Span(lo: d.minX + 10, hi: d.maxX - 10)]))
        }
        ledges += windowLedges(raws, screens: screens.map { ($0.frame, $0.visibleFrame) })
        for (n, s) in screens.enumerated() {
            let f = CGRect(x: s.frame.minX, y: s.frame.minY - 10, width: s.frame.width, height: 10)
            ledges.append(Ledge(id: Ledge.floorBase - n, rect: f, spans: [Span(lo: f.minX, hi: f.maxX)]))
        }
        return ledges
    }

    // MARK: Dock

    /// The Dock's outline. Exact if Accessibility is allowed, otherwise estimated from the Dock's settings.
    func dockRect() -> CGRect? {
        if Date().timeIntervalSince(dockStamp) < 3 { return dockCache }
        dockStamp = Date()
        dockCache = nil
        // A Dock at the bottom, not hidden, leaves a gap under the usable area of one screen.
        guard let screen = NSScreen.screens.first(where: { $0.visibleFrame.minY - $0.frame.minY > 24 }) else { return nil }
        if AXIsProcessTrusted(), let exact = axDockRect(), screen.frame.intersects(exact) {
            dockCache = exact
        } else {
            dockCache = estimatedDockRect(on: screen)
        }
        return dockCache
    }

    private func axDockRect() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let H = NSScreen.screens.first?.frame.height else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &kids) == .success,
              let list = (kids as? [AXUIElement])?.first else { return nil }
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(list, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(list, kAXSizeAttribute as CFString, &s) == .success else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pos)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return cocoaRect(fromQuartz: CGRect(origin: pos, size: size), primaryHeight: H)
    }

    private func estimatedDockRect(on screen: NSScreen) -> CGRect {
        let dock = UserDefaults(suiteName: "com.apple.dock")
        let tile = CGFloat((dock?.object(forKey: "tilesize") as? Double) ?? 48)
        func ids(_ key: String) -> [String] {
            (dock?.array(forKey: key) as? [[String: Any]] ?? []).map {
                (($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String) ?? UUID().uuidString
            }
        }
        let pinned = ids("persistent-apps"), others = ids("persistent-others")
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !pinned.contains($0.bundleIdentifier ?? "")
                && $0.bundleIdentifier != "com.apple.finder"
        }.count
        let icons = pinned.count + others.count + running + 2        // + Finder and Trash
        let inset = screen.visibleFrame.minY - screen.frame.minY
        let width = min(screen.frame.width - 20, CGFloat(icons) * (tile * 1.08) + 30)
        return CGRect(x: screen.frame.midX - width / 2, y: screen.frame.minY, width: width, height: inset - 3)
    }
}
