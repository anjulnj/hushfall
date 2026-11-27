// Core.swift: the pure logic of Hushfall (no windows, no drawing), so it can be tested.
// Used by: Overlay.swift (piles), Surfaces.swift (visible edges), Tests (SelfTest.swift).
import AppKit

// MARK: - Visible parts of a window's top edge

/// A stretch of x coordinates, from lo to hi.
struct Span: Equatable {
    var lo: CGFloat
    var hi: CGFloat
    var width: CGFloat { hi - lo }
}

/// Removes `cuts` from `base` and returns what is left (pieces narrower than `minWidth` are dropped).
func subtractSpans(_ base: Span, _ cuts: [Span], minWidth: CGFloat = 12) -> [Span] {
    var left = [base]
    for c in cuts {
        var next: [Span] = []
        for s in left {
            if c.hi <= s.lo || c.lo >= s.hi { next.append(s); continue }
            if c.lo > s.lo { next.append(Span(lo: s.lo, hi: c.lo)) }
            if c.hi < s.hi { next.append(Span(lo: c.hi, hi: s.hi)) }
        }
        left = next
    }
    return left.filter { $0.width >= minWidth }
}

/// macOS window lists count y downwards from the top of the main screen; AppKit counts upwards.
func cocoaRect(fromQuartz r: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: r.minX, y: primaryHeight - r.minY - r.height, width: r.width, height: r.height)
}

// MARK: - A pile of snow (or leaves, petals, ...)

/// Heights of a pile, one number every `step` points along a ledge.
struct PileModel {
    static let step: CGFloat = 4
    private(set) var heights: [CGFloat]
    private let shape: [CGFloat]          // how high each column may become, 0...1
    var maxDepth: CGFloat

    init(width: CGFloat, maxDepth: CGFloat, seed: UInt64) {
        let n = max(2, Int(width / PileModel.step) + 1)
        var rng = SeededRandom(seed: seed)
        let p1 = rng.unit() * 6.28, p2 = rng.unit() * 6.28, p3 = rng.unit() * 6.28
        shape = (0..<n).map { i in
            let x = CGFloat(i) * PileModel.step
            // gentle lumps made of three waves, and thinner toward both ends
            let lumps = 0.72 + 0.14 * sin(x / 47 + p1) + 0.09 * sin(x / 19 + p2) + 0.05 * sin(x / 9 + p3)
            let edge = min(1, min(x, width - x) / 22)
            return max(0, lumps) * (0.25 + 0.75 * sqrt(max(0, edge)))
        }
        heights = Array(repeating: 0, count: n)
        self.maxDepth = maxDepth
    }

    var peak: CGFloat { heights.max() ?? 0 }
    var isFull: Bool {
        for i in heights.indices where heights[i] < shape[i] * maxDepth - 0.05 { return false }
        return true
    }

    /// Adds `amount` points of snow (before the shape is applied). Returns false if nothing changed.
    @discardableResult
    mutating func grow(by amount: CGFloat) -> Bool {
        var changed = false
        for i in heights.indices {
            let limit = shape[i] * maxDepth
            if heights[i] < limit {
                heights[i] = min(limit, heights[i] + amount * (0.4 + shape[i]))
                changed = true
            }
        }
        return changed
    }

    /// Something lands at x: the pile rises there, and steep sides slump a little, as snow does.
    mutating func deposit(at x: CGFloat, amount: CGFloat, radius: CGFloat) {
        guard amount > 0, radius > 0 else { return }
        let first = max(0, Int((x - radius) / PileModel.step)), last = min(heights.count - 1, Int((x + radius) / PileModel.step))
        guard first <= last else { return }
        for i in first...last {
            let d = abs(CGFloat(i) * PileModel.step - x) / radius
            guard d < 1 else { continue }
            let limit = shape[i] * maxDepth * 1.35          // heaps may stand a bit above the even snow
            if heights[i] < limit { heights[i] = min(limit, heights[i] + amount * (1 - d * d)) }
        }
        let lo = max(1, first - 3), hi = min(heights.count - 1, last + 3)
        guard lo <= hi else { return }
        for i in lo...hi {
            let step = heights[i] - heights[i - 1]
            if abs(step) > 3.5 {
                let move = (abs(step) - 3.5) / 2 * (step > 0 ? 1 : -1)
                heights[i] -= move; heights[i - 1] += move
            }
        }
    }

    /// Takes everything between two positions away and says how high it was on average.
    mutating func take(from a: CGFloat, to b: CGFloat) -> CGFloat {
        let first = max(0, Int((a / PileModel.step).rounded())), last = min(heights.count - 1, Int((b / PileModel.step).rounded()))
        guard first <= last else { return 0 }
        var sum: CGFloat = 0
        for i in first...last { sum += heights[i]; heights[i] = 0 }
        return sum / CGFloat(last - first + 1)
    }

    /// Scoops snow out around column position x.
    mutating func carve(at x: CGFloat, radius: CGFloat) {
        for i in heights.indices {
            let d = abs(CGFloat(i) * PileModel.step - x)
            if d < radius { heights[i] *= d / radius }
        }
    }

    /// A heap at x, used for what the plow leaves behind.
    mutating func heap(at x: CGFloat, radius: CGFloat, height: CGFloat) {
        for i in heights.indices {
            let d = abs(CGFloat(i) * PileModel.step - x)
            if d < radius {
                let h = height * (1 - (d / radius) * (d / radius))
                heights[i] = max(heights[i], h)
            }
        }
    }

    /// Removes everything left of x (the plow passing by).
    mutating func clear(upTo x: CGFloat) {
        for i in heights.indices where CGFloat(i) * PileModel.step <= x { heights[i] = min(heights[i], 1.5) }
    }

    mutating func reset() { heights = heights.map { _ in 0 } }
}

/// Small repeatable random numbers, so a pile keeps the same lumps.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 2685821657736338717 &+ 0x9E3779B97F4A7C15 }
    mutating func unit() -> CGFloat {
        state ^= state >> 12; state ^= state << 25; state ^= state >> 27
        return CGFloat((state &* 2685821657736338717) >> 11) / CGFloat(1 << 53)
    }
}

// MARK: - Settings (saved between starts)

struct SavedFriend: Codable, Equatable {
    var kind: String
    var hat: String
    var face: String
    var neck: String
    var tint: Int
    var x: Double
    var clothes: String? = nil      // optional, so friends saved by an older version still open
    var held: String? = nil
    var decor: [String]? = nil
}

struct Settings: Codable, Equatable {
    var theme = "snow"
    var amount = 1.0          // how many flakes, 0.1 ... 2.5
    var wind = 0.0            // -1 left ... +1 right
    var size = 1.0            // flake size
    var speed = 1.0           // fall speed
    var depth = 1.0           // how deep piles may get
    var falling = true
    var piles = true
    var lights = false        // fairy lights along window tops
    var glow = true           // soft colour glow at the top of the screen
    var visitors = true       // friends peek in (and the plow drives by) now and then
    var peekOver = false      // peeking friends may appear over your windows
    var grab = true           // pull balls out of piles with the mouse
    var ecoOnBattery = true   // fewer flakes in Low Power Mode
    var showDockIcon = true
    var placement = "behind"  // "behind" my windows, in "front", or "everywhere" (front, full-screen apps too)
    var followDay = true      // the scene follows the time of day and the season
    var dayPlan = ["auto", "auto", "auto", "auto"]    // morning, afternoon, evening, night: "auto" or a theme id
    var mainScreenOnly = false
    var friends: [SavedFriend] = []

    init() {}

    // Tolerates settings files written by an older version: missing keys keep their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        theme = v(.theme, theme); amount = v(.amount, amount); wind = v(.wind, wind)
        size = v(.size, size); speed = v(.speed, speed); depth = v(.depth, depth)
        falling = v(.falling, falling); piles = v(.piles, piles); lights = v(.lights, lights)
        glow = v(.glow, glow); visitors = v(.visitors, visitors); peekOver = v(.peekOver, peekOver); grab = v(.grab, grab)
        ecoOnBattery = v(.ecoOnBattery, ecoOnBattery); showDockIcon = v(.showDockIcon, showDockIcon)
        placement = v(.placement, placement); followDay = v(.followDay, followDay); dayPlan = v(.dayPlan, dayPlan)
        friends = v(.friends, friends); mainScreenOnly = v(.mainScreenOnly, mainScreenOnly)
    }

    static let key = "settings.v1"
    static func load(_ store: UserDefaults = .standard) -> Settings {
        guard let d = store.data(forKey: key), let s = try? JSONDecoder().decode(Settings.self, from: d) else { return Settings() }
        return s
    }
    func save(_ store: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(self) { store.set(d, forKey: Settings.key) }
    }
}

// MARK: - Follow the day

enum DayPlan {
    static let parts = ["Morning", "Afternoon", "Evening", "Night"]      // 6-11, 11-17, 17-22, 22-6

    static func part(hour: Int) -> Int { hour >= 6 && hour < 11 ? 0 : hour >= 11 && hour < 17 ? 1 : hour >= 17 && hour < 22 ? 2 : 3 }

    struct Mood: Equatable {
        var theme: String
        var amount: Double       // share of your "Amount" setting: calmer during working hours
        var sky: UInt32          // colour of the glow at the top of the screen
    }

    /// The scene for a moment. Your own choice for that part of the day wins over the season and holidays.
    static func mood(month: Int, day: Int, hour: Int, plan: [String]) -> Mood {
        let p = part(hour: hour)
        let chosen = p < plan.count ? plan[p] : "auto"
        let theme = chosen != "auto" ? chosen : seasonal(month: month, day: day, part: p)
        return Mood(theme: theme, amount: [0.8, 0.65, 1.0, 0.75][p], sky: [0xFFB38A, 0x6FC3FF, 0xFF7A59, 0x4B36C9][p])
    }

    static func mood(at date: Date, plan: [String]) -> Mood {
        let c = Calendar.current.dateComponents([.month, .day, .hour], from: date)
        return mood(month: c.month ?? 1, day: c.day ?? 1, hour: c.hour ?? 12, plan: plan)
    }

    /// Seasons of the northern half of the world, with a few special days.
    static func seasonal(month: Int, day: Int, part: Int) -> String {
        if month == 10 && day >= 25 { return "halloween" }
        if month == 2 && day == 14 { return "love" }
        if month == 1 && day == 1 || month == 12 && day == 31 && part >= 2 { return "party" }
        if month == 12 && (day >= 24 && day <= 26 || part == 2) { return "christmas" }
        if part == 3 { return month >= 6 && month <= 8 ? "fireflies" : "space" }
        switch month {
        case 3...5: return "sakura"
        case 6...8: return part == 2 ? "fireflies" : "bubbles"
        case 9...11: return "autumn"
        default: return "snow"
        }
    }
}

// MARK: - Small helpers

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

/// Draws into a new picture of the given size in points (2 pixels per point).
func makeImage(_ w: CGFloat, _ h: CGFloat, scale: CGFloat = 2, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: max(1, Int(w * scale)), height: max(1, Int(h * scale)), bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    draw(ctx)
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: url)
}
