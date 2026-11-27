// Themes.swift: the twelve scenes. To add one, copy an entry in `Theme.all` and change it.
// Used by: Overlay.swift (weather, piles, visitors), Panel.swift (theme cards).
import AppKit

/// One kind of falling thing. Several layers with different sizes give depth.
struct Flake {
    var image: String
    var rate: Float            // how many per second on a 1500 point wide screen
    var speed: CGFloat         // points per second
    var scale: CGFloat
    var alpha: Float = 1
    var spin: CGFloat = 0      // radians per second
    var sway: CGFloat = 12     // sideways wander
}

enum Motion { case fall, rise, drift }         // drift: slow floating anywhere (fireflies)
enum PileStyle { case none, soft, litter, water, grass }

struct Theme {
    var id: String
    var name: String
    var icon: String                  // shown on the card and in the menu bar
    var card: (UInt32, UInt32)        // card gradient, top and bottom
    var motion: Motion
    var flakes: [Flake]
    var pile: PileStyle
    var pileTop: UInt32
    var pileShade: UInt32
    var pileDepth: CGFloat            // deepest pile in points
    var growth: CGFloat               // points per second at normal amount
    var litter: [String] = []         // pictures scattered on the pile
    var glow: UInt32                  // soft colour at the top of the screen
    var friend: String                // who peeks in, and what three balls turn into

    static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? all[0] }

    static let all: [Theme] = [
        Theme(id: "snow", name: "Snowfall", icon: "❄️", card: (0x1B2A5A, 0x5E7FD6), motion: .fall,
              flakes: [Flake(image: "flakeSoft", rate: 22, speed: 32, scale: 0.35, alpha: 0.7),
                       Flake(image: "flakeSoft", rate: 10, speed: 55, scale: 0.65, alpha: 0.9, sway: 18),
                       Flake(image: "flakeStar", rate: 3, speed: 70, scale: 0.7, spin: 0.9, sway: 24)],
              pile: .soft, pileTop: 0xFFFFFF, pileShade: 0xBFD2F5, pileDepth: 28, growth: 0.45,
              glow: 0x4A6CFF, friend: "snowman"),
        Theme(id: "christmas", name: "Christmas", icon: "🎄", card: (0x0E3B2C, 0xB3263A), motion: .fall,
              flakes: [Flake(image: "flakeSoft", rate: 18, speed: 34, scale: 0.4, alpha: 0.75),
                       Flake(image: "flakeStar", rate: 5, speed: 52, scale: 0.8, spin: 0.7, sway: 20),
                       Flake(image: "star", rate: 0.8, speed: 40, scale: 0.7, spin: 0.4)],
              pile: .soft, pileTop: 0xFFFFFF, pileShade: 0xC9D8EE, pileDepth: 20, growth: 0.4,
              glow: 0xC0303F, friend: "tree"),
        Theme(id: "sakura", name: "Sakura", icon: "🌸", card: (0x6D3B6E, 0xFF9EC2), motion: .fall,
              flakes: [Flake(image: "petalPink", rate: 6, speed: 38, scale: 0.8, spin: 1.4, sway: 30),
                       Flake(image: "petalWhite", rate: 4, speed: 26, scale: 0.55, alpha: 0.85, spin: -1.0, sway: 24)],
              pile: .litter, pileTop: 0xFFC4DA, pileShade: 0xE88AAE, pileDepth: 9, growth: 0.2,
              litter: ["petalPink", "petalWhite"], glow: 0xFF7FB0, friend: "bunny"),
        Theme(id: "autumn", name: "Autumn", icon: "🍁", card: (0x5A2415, 0xE9932F), motion: .fall,
              flakes: [Flake(image: "leafRed", rate: 1.6, speed: 48, scale: 0.85, spin: 1.2, sway: 40),
                       Flake(image: "leafOrange", rate: 2.0, speed: 42, scale: 0.75, spin: -1.5, sway: 36),
                       Flake(image: "leafGold", rate: 1.6, speed: 36, scale: 0.6, alpha: 0.95, spin: 0.9, sway: 32)],
              pile: .litter, pileTop: 0xD9772B, pileShade: 0x8C3F18, pileDepth: 11, growth: 0.22,
              litter: ["leafRed", "leafOrange", "leafGold"], glow: 0xFF8A1F, friend: "pumpkin"),
        Theme(id: "rain", name: "Rainy day", icon: "🌧️", card: (0x16222F, 0x4E7391), motion: .fall,
              flakes: [Flake(image: "rain", rate: 45, speed: 620, scale: 0.7, alpha: 0.5, sway: 0),
                       Flake(image: "rain", rate: 22, speed: 840, scale: 1.0, alpha: 0.75, sway: 0)],
              pile: .water, pileTop: 0xCDE8FF, pileShade: 0x6FA6D6, pileDepth: 3, growth: 0.5,
              glow: 0x3D6C8F, friend: "frog"),
        Theme(id: "fireflies", name: "Fireflies", icon: "✨", card: (0x07201A, 0x3E7D4A), motion: .drift,
              flakes: [Flake(image: "firefly", rate: 2.2, speed: 16, scale: 0.8, sway: 30),
                       Flake(image: "firefly", rate: 2.5, speed: 9, scale: 0.4, alpha: 0.7, sway: 18)],
              pile: .grass, pileTop: 0x7BCB5A, pileShade: 0x2F6B35, pileDepth: 9, growth: 0.5,
              glow: 0x2F8F5B, friend: "mushroom"),
        Theme(id: "party", name: "Party", icon: "🎉", card: (0x3B1E7A, 0xFF5C8A), motion: .fall,
              flakes: ["confettiPink", "confettiBlue", "confettiYellow", "confettiGreen", "confettiViolet"].map {
                  Flake(image: $0, rate: 2.4, speed: 80, scale: 0.8, spin: 3.2, sway: 34) },
              pile: .litter, pileTop: 0xE9DDFF, pileShade: 0xA78BFA, pileDepth: 6, growth: 0.25,
              litter: ["confettiPink", "confettiBlue", "confettiYellow", "confettiGreen"],
              glow: 0xB84CFF, friend: "bear"),
        Theme(id: "love", name: "Hearts", icon: "💗", card: (0x5B1132, 0xFF6F91), motion: .rise,
              flakes: [Flake(image: "heartRed", rate: 1.6, speed: 40, scale: 0.9, sway: 22),
                       Flake(image: "heartPink", rate: 2.6, speed: 26, scale: 0.6, alpha: 0.85, sway: 18)],
              pile: .none, pileTop: 0xFF8FB1, pileShade: 0xD94A72, pileDepth: 0, growth: 0,
              glow: 0xFF4D7D, friend: "cat"),
        Theme(id: "bubbles", name: "Bubbles", icon: "🫧", card: (0x0B3C5D, 0x59C3E8), motion: .rise,
              flakes: [Flake(image: "bubble", rate: 1.4, speed: 46, scale: 1.0, alpha: 0.9, sway: 26),
                       Flake(image: "bubble", rate: 2.8, speed: 30, scale: 0.45, alpha: 0.75, sway: 20)],
              pile: .water, pileTop: 0xBDF0FF, pileShade: 0x4AAFD6, pileDepth: 4, growth: 0.4,
              glow: 0x1FA8D8, friend: "duck"),
        Theme(id: "halloween", name: "Spooky", icon: "🎃", card: (0x160A26, 0xE5671A), motion: .drift,
              flakes: [Flake(image: "bat", rate: 0.7, speed: 48, scale: 0.9, sway: 50),
                       Flake(image: "ember", rate: 5, speed: 18, scale: 0.55, alpha: 0.85, sway: 20)],
              pile: .soft, pileTop: 0x6A4A8C, pileShade: 0x2A1840, pileDepth: 10, growth: 0.3,
              glow: 0x7A28CB, friend: "ghost"),
        Theme(id: "crystals", name: "Crystal lab", icon: "💎", card: (0x0F1F4B, 0x45C7C1), motion: .fall,
              flakes: [Flake(image: "octaBlue", rate: 2.2, speed: 34, scale: 0.75, spin: 0.7, sway: 16),
                       Flake(image: "octaTeal", rate: 1.8, speed: 26, scale: 0.55, alpha: 0.9, spin: -0.5, sway: 14),
                       Flake(image: "octaViolet", rate: 1.0, speed: 44, scale: 0.95, spin: 0.9, sway: 18),
                       Flake(image: "spark", rate: 3, speed: 20, scale: 0.7, alpha: 0.8)],
              pile: .litter, pileTop: 0xC9F4FF, pileShade: 0x4F86C6, pileDepth: 10, growth: 0.22,
              litter: ["octaBlue", "octaTeal", "octaViolet"], glow: 0x2BB7C9, friend: "robot"),
        Theme(id: "space", name: "Starry night", icon: "🌠", card: (0x050816, 0x3B2E78), motion: .drift,
              flakes: [Flake(image: "spark", rate: 6, speed: 7, scale: 0.7, alpha: 0.9, sway: 6),
                       Flake(image: "star", rate: 0.9, speed: 12, scale: 0.8, spin: 0.5, sway: 8),
                       Flake(image: "star", rate: 0.25, speed: 220, scale: 0.6, spin: 2, sway: 0)],
              pile: .none, pileTop: 0xE8E4FF, pileShade: 0x7C6BD6, pileDepth: 0, growth: 0,
              glow: 0x4B36C9, friend: "penguin"),
    ]
}
