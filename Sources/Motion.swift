// Motion.swift: how things move. Pure arithmetic, no drawing, so it is easy to test and to tune.
//   - Air: a wind with gusts and swirls that neighbouring flakes share, and the wake behind the pointer
//   - Manner: how each kind of thing behaves in that air (snow drifts, leaves swing and flip, bubbles wobble)
// Used by: Weather.swift.
import Foundation
import simd

enum Manner: Equatable {
    case snow, leaf, petal, confetti, rain, bubble, firefly, ember, bat, heart, crystal, twinkle, droplet, chunk

    static func of(_ name: String) -> Manner {
        if name.hasPrefix("flake") { return .snow }
        if name.hasPrefix("leaf") { return .leaf }
        if name.hasPrefix("petal") { return .petal }
        if name.hasPrefix("confetti") { return .confetti }
        if name.hasPrefix("heart") { return .heart }
        if name.hasPrefix("octa") { return .crystal }
        switch name {
        case "rain": return .rain
        case "bubble": return .bubble
        case "firefly": return .firefly
        case "ember": return .ember
        case "bat": return .bat
        case "drop": return .droplet
        case "lump": return .chunk
        default: return .twinkle
        }
    }

    /// How quickly it takes on the speed of the air: heavy things slowly, light things at once.
    var drag: Float {
        switch self {
        case .rain: return 9
        case .chunk: return 0.45
        case .droplet: return 0.8
        case .leaf: return 1.5
        case .confetti, .petal: return 1.9
        case .bubble: return 1.2
        case .bat: return 2.5
        default: return 1.7
        }
    }
    /// How much the wind moves it.
    var windShare: Float {
        switch self {
        case .rain: return 0.55
        case .chunk, .droplet: return 0.15
        case .bat: return 0.25
        case .firefly: return 0.35
        case .leaf, .petal: return 1.25
        default: return 1
        }
    }
    var gravity: Float { self == .chunk ? 620 : self == .droplet ? 420 : 0 }
}

/// A puff of moving air left behind by the pointer.
struct Wake {
    var at: SIMD2<Float>
    var velocity: SIMD2<Float>
    var spin: Float
    var age: Float = 0
}

struct Air {
    private(set) var time: Float = 0
    private(set) var gust: Float = 0            // extra sideways speed right now
    var wind: Float = 0                         // your slider, -1 ... 1
    var wakes: [Wake] = []

    mutating func advance(_ dt: Float) {
        time += dt
        // gusts: three slow waves that rarely line up, sharpened so that calm spells and pushes alternate
        let raw = sin(time * 0.21) + 0.6 * sin(time * 0.53 + 1.7) + 0.35 * sin(time * 1.13 + 4.2)
        let sharp = raw * abs(raw) / 2.2
        gust = sharp * (14 + abs(wind) * 30) + (wind != 0 ? wind * 12 * max(0, sin(time * 0.37)) : 0)
        for i in wakes.indices {
            wakes[i].age += dt
            wakes[i].at += wakes[i].velocity * dt * 0.35
            wakes[i].velocity *= exp(-dt * 2.2)
        }
        wakes.removeAll { $0.age > 1.4 }
    }

    /// Records the pointer passing: the air there is dragged along and curls.
    mutating func stir(at point: SIMD2<Float>, velocity: SIMD2<Float>) {
        let speed = simd_length(velocity)
        guard speed > 40 else { return }
        let v = velocity * min(1, 900 / speed)
        wakes.append(Wake(at: point, velocity: v * 0.75, spin: (v.x >= 0 ? -1 : 1) * min(260, speed * 0.35)))
        if wakes.count > 14 { wakes.removeFirst(wakes.count - 14) }
    }

    /// The speed of the air at a place. `swirls` is smooth, so things close together move together.
    func flow(at p: SIMD2<Float>) -> SIMD2<Float> {
        let t = time
        let sx = sin(p.y * 0.0121 + t * 0.62) * cos(p.x * 0.0067 - t * 0.41) + 0.5 * sin(p.y * 0.0293 - t * 0.9 + p.x * 0.011)
        let sy = cos(p.x * 0.0103 + t * 0.47) * sin(p.y * 0.0079 + t * 0.33) + 0.4 * cos(p.x * 0.027 + t * 0.8)
        var v = SIMD2<Float>(wind * 55 + gust * (0.8 + 0.2 * sin(p.y * 0.004 + t)) + sx * 13, sy * 8)
        for w in wakes {
            let d = p - w.at
            let r2 = simd_length_squared(d)
            if r2 > 14400 { continue }                  // 120 points
            let near = (1 - r2 / 14400), fade = exp(-w.age * 2.4)
            let r = max(6, sqrt(r2))
            let curl = SIMD2<Float>(-d.y, d.x) / r
            v += (w.velocity + curl * w.spin * (r / 60) * near) * near * fade
        }
        return v
    }
}

/// One thing in the air.
struct Particle {
    var at: SIMD2<Float>                       // screen coordinates
    var velocity: SIMD2<Float> = .zero
    var manner: Manner
    var cell: Int
    var size: Float                            // factor on the picture's natural size
    var depth: Float                           // 0 far ... 1 near: far ones are smaller, slower and fainter
    var alpha: Float
    var fall: Float                            // its own falling (or rising, negative) speed
    var phase: Float
    var rate: Float                            // how fast it swings, flips or flickers
    var angle: Float = 0
    var spin: Float = 0
    var flip: Float = 0
    var age: Float = 0
    var delay: Float = 0                       // not yet born
    var front: Bool                            // drawn in front of windows, and able to land on them
    var lands: Bool
    var carries: Float = 0                     // snow it adds to a pile
    var spread: Float = 11
    var origin: Int = Int.min
    var settling: Float = 0                    // > 0: touching down and melting into the pile
    var bounced = false
    var ambient = true                         // part of the steady weather (replaced when it leaves)
}

extension Particle {
    /// Moves it on by `dt` seconds. Returns how it should look: sideways squeeze (flipping) and brightness.
    mutating func advance(_ dt: Float, air: Air) {
        age += dt
        let wind = air.flow(at: at) * manner.windShare * (0.35 + 0.65 * depth)
        var target = SIMD2<Float>(wind.x, wind.y - fall)
        switch manner {
        case .snow:
            target.x += sin(age * rate + phase) * 9 * depth
            angle += spin * dt
        case .leaf:
            // a pendulum: swings from side to side, drops when edge-on, glides when flat
            let s = sin(age * rate + phase), c = cos(age * rate + phase)
            target.x += c * 62 * depth
            target.y = wind.y - fall * (0.35 + 1.25 * s * s)
            angle = s * 0.95 + sin(age * 0.7 + phase) * 0.35
            flip += dt * (1.2 + abs(air.gust) * 0.03 + abs(c) * 1.8)
        case .petal:
            let s = sin(age * rate + phase)
            target.x += s * 34 * depth
            target.y += abs(s) * fall * 0.35
            angle += spin * dt * (0.5 + abs(s))
            flip += dt * (2.2 + abs(s) * 2)
        case .confetti:
            target.x += sin(age * rate + phase) * 28
            target.y += sin(age * rate * 2.1 + phase) * fall * 0.3
            angle += spin * dt
            flip += dt * (5 + rate)
        case .bubble:
            target.x += sin(age * rate + phase) * 16
            angle = sin(age * 1.3 + phase) * 0.25
        case .firefly:
            // wanders: its heading turns smoothly, its speed comes and goes
            let heading = phase + sin(age * 0.43 * rate + phase) * 2.6 + sin(age * 0.19 + phase * 3) * 3
            let pace = abs(fall) * (0.4 + 0.9 * max(0, sin(age * 0.8 + phase)))
            target = SIMD2(cos(heading), sin(heading)) * pace + wind * 0.4
        case .ember:
            target.x += sin(age * rate * 1.7 + phase) * 22 + sin(age * 7 + phase) * 6
        case .bat:
            let dir: Float = sin(phase * 7) > 0 ? 1 : -1
            target = SIMD2(dir * abs(fall) * 1.5 + wind.x, sin(age * rate * 1.6 + phase) * 34)
        case .heart:
            target.x += sin(age * rate + phase) * 24
            angle = sin(age * rate + phase) * 0.28
        case .crystal:
            target.x += sin(age * rate * 0.7 + phase) * 11
            angle += spin * dt
            flip += dt * (0.9 + rate * 0.5)
        case .twinkle:
            target = SIMD2(wind.x * 0.2 + sin(age * 0.3 + phase) * 3, -fall + sin(age * 0.5 + phase) * 2)
            angle += spin * dt
        case .rain:
            target = SIMD2(wind.x * 1.4, -fall)
        case .droplet, .chunk:
            angle += spin * dt
        }
        if manner.gravity > 0 {
            velocity.y -= manner.gravity * dt
            velocity += (SIMD2(wind.x, 0) - SIMD2(velocity.x, 0)) * (1 - exp(-manner.drag * dt))
        } else {
            velocity += (target - velocity) * (1 - exp(-manner.drag * dt))
        }
        at += velocity * dt
        if manner == .rain { angle = atan2(velocity.x, -velocity.y) }
    }

    /// Squeeze, stretch, brightness and opacity for drawing.
    func look() -> (wide: Float, tall: Float, shade: Float, alpha: Float) {
        var wide: Float = 1, tall: Float = 1, shade: Float = 1, a = alpha
        switch manner {
        case .leaf, .petal, .confetti, .crystal:
            let c = cos(flip + phase)
            wide = max(0.1, abs(c))                                // seen edge-on it is a sliver
            shade = c < 0 ? 0.68 : 1                               // the back is darker
            if manner == .crystal && c > 0.965 { shade = 1.5 }     // a glint
            if manner == .confetti && c > 0.93 { shade = 1.35 }
        case .bubble:
            let w = sin(age * 5.5 + phase) * 0.07
            wide = 1 + w; tall = 1 - w
        case .firefly:
            let glow = 0.5 + 0.5 * sin(age * rate * 2.2 + phase)
            a *= 0.2 + 0.8 * glow * glow
            wide = 0.8 + 0.35 * glow; tall = wide
        case .ember:
            a *= 0.55 + 0.45 * sin(age * 11 + phase) * sin(age * 4.3 + phase * 2)
        case .bat:
            tall = 0.45 + 0.55 * abs(sin(age * 11 + phase))        // wing beats
        case .heart:
            let beat = 1 + 0.12 * max(0, sin(age * 4 + phase))
            wide = beat; tall = beat
        case .twinkle:
            a *= 0.45 + 0.55 * abs(sin(age * rate + phase))
        default: break
        }
        return (wide, tall, shade, a)
    }
}
