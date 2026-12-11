import Foundation

// MARK: - Christmas tree (shape and drawing; its physics is in Bodies.swift)

/// The tree, in local points (origin at the base, y up is negative).
enum TreeShape {
    /// Tiers bottom to top: width, height, y of the tier's bottom edge.
    static let tiers: [(w: Float, h: Float, bottom: Float)] = [
        (86, 42, -12), (70, 38, -36), (54, 34, -58), (38, 30, -78),
    ]
    static let green = SIMD4<Float>(0.13, 0.46, 0.24, 1)
    static let star = Vec2(0, -110)

    static let parts: [Part] = [
        P(Prim.rect, 0, -14, 8, 8, 0.40, 0.25, 0.13, ex: 1),                 // trunk
        P(Prim.rect, 0, -6, 24, 12, 0.72, 0.12, 0.13, ex: 3, ey: 0.4),       // pot
        P(Prim.rect, 0, -11, 28, 4, 0.88, 0.68, 0.22, ex: 1.5, ey: 0.3),     // pot rim
    ]

    /// Baubles: x, y, colour index.
    static let baubles: [(x: Float, y: Float, c: Int)] = [
        (-30, -17, 0), (-8, -21, 1), (16, -16, 2), (32, -19, 3),
        (-22, -41, 1), (6, -44, 3), (25, -40, 0),
        (-15, -63, 2), (12, -61, 0),
        (-6, -84, 3), (9, -89, 1),
    ]
    static let baubleColors: [SIMD3<Float>] = [
        SIMD3(0.86, 0.10, 0.12), SIMD3(0.96, 0.76, 0.22), SIMD3(0.20, 0.42, 0.92), SIMD3(0.86, 0.88, 0.93),
    ]

    /// Garland lights: a gentle swag across each tier.
    static let lights: [Vec2] = tiers.flatMap { tier -> [Vec2] in
        (0..<5).map { k -> Vec2 in
            let u = Float(k) / 4
            let x = (u - 0.5) * tier.w * 0.55
            let y = tier.bottom - 9 - tier.h * 0.12 + 5 * sin(u * Float.pi)
            return Vec2(x, y)
        }
    }

    /// Half-width of the tree at a height above its base (for catching flakes).
    static func halfWidth(atHeight y: Float) -> Float {
        var best: Float = 0
        for t in tiers {
            let b = -t.bottom
            if y >= b && y <= b + t.h { best = max(best, t.w / 2 * (1 - (y - b) / t.h)) }
        }
        return best
    }
}

extension World {
    func drawTree(_ b: Body, _ t: Float, _ out: inout [Instance]) {
        let p = Painter(origin: b.pos, angle: b.angle)

        for part in TreeShape.parts {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        for tier in TreeShape.tiers {
            p.add(&out, Prim.tier, 0, tier.bottom - tier.h / 2, tier.w, tier.h, TreeShape.green,
                  extra: SIMD2(0, b.snow))
        }
        for b in TreeShape.baubles {
            let c = TreeShape.baubleColors[b.c]
            p.add(&out, Prim.circle, b.x, b.y, 7, 7, SIMD4(c.x, c.y, c.z, 1), extra: SIMD2(0, 0.8))
        }
        for (i, l) in TreeShape.lights.enumerated() {
            let c = lightColor(i + 3)
            let lv = lightLevel(i + 500, t)
            p.add(&out, Prim.circle, l.x, l.y, 3.6, 3.6,
                  SIMD4(c.x * (0.35 + 0.65 * lv), c.y * (0.35 + 0.65 * lv), c.z * (0.35 + 0.65 * lv), 1),
                  extra: SIMD2(0, 0.5))
            p.add(&out, Prim.glow, l.x, l.y, 18, 18, SIMD4(c.x, c.y, c.z, 0.7 * lv))
        }
        let shine = 0.8 + 0.2 * sin(t * 2.2)
        p.add(&out, Prim.glow, TreeShape.star.x, TreeShape.star.y, 70, 70, SIMD4(1, 0.85, 0.4, 0.6 * shine))
        p.add(&out, Prim.star, TreeShape.star.x, TreeShape.star.y, 22, 22, SIMD4(1, 0.82, 0.25, 1),
              extra: SIMD2(shine, 0))
    }
}

// MARK: - String lights

extension World {
    static let palettes: [[SIMD3<Float>]] = [
        [SIMD3(1, 0.16, 0.14), SIMD3(0.15, 0.85, 0.30), SIMD3(0.25, 0.50, 1),
         SIMD3(1, 0.65, 0.10), SIMD3(0.95, 0.30, 0.75)],                       // classic
        [SIMD3(1, 0.80, 0.48)],                                                 // warm white
        [SIMD3(0.55, 0.82, 1), SIMD3(0.92, 0.96, 1), SIMD3(0.40, 0.58, 1)],    // icy
    ]

    func lightColor(_ i: Int) -> SIMD3<Float> {
        let pal = World.palettes[config.lightPalette.rawValue]
        return pal[((i % pal.count) + pal.count) % pal.count]
    }

    /// Brightness 0...1 of bulb `i` at time `t` for the current pattern.
    func lightLevel(_ i: Int, _ t: Float) -> Float {
        switch config.lightPattern {
        case .steady:
            return 1
        case .twinkle:
            let h = World.hash(i, 7)
            let s = sin(t * (0.8 + h * 2.2) + h * 40)
            return 0.62 + 0.38 * s
        case .chase:
            let s = 0.5 + 0.5 * sin(t * 4 - Float(i) * 1.1)
            return 0.12 + 0.88 * s * s * s
        case .breathe:
            return 0.25 + 0.75 * (0.5 + 0.5 * sin(t * 1.6))
        case .party:
            let beat = Int(t * 2.2)
            return World.hash(i &+ beat &* 31, 11) > 0.5 ? 1 : 0.12
        }
    }

    /// A strand swagged between hooks just under the menu bar of each screen.
    func buildLightInstances(_ out: inout [Instance], _ t: Float) {
        guard config.lightsOn else { return }
        let wire = SIMD4<Float>(0.07, 0.16, 0.09, 1)
        for (k, sc) in screens.enumerated() {
            let left = sc.frame.minX, width = sc.frame.w
            let y0 = sc.topY + 3
            let segs = max(1, Int((width / 190).rounded()))
            let segW = width / Float(segs)
            let sag: Float = 16
            func curve(_ x: Float) -> (y: Float, slope: Float) {
                var u = (x - left).truncatingRemainder(dividingBy: segW) / segW
                if u < 0 { u += 1 }
                return (y0 + sag * 4 * u * (1 - u), sag * 4 * (1 - 2 * u) / segW)
            }

            // Wire, in short straight pieces.
            let step: Float = 6
            var x = left
            while x < left + width {
                let x2 = min(x + step, left + width)
                let segEnd = (Float(Int((x - left) / segW)) + 1) * segW + left
                var xb = min(x2, segEnd)
                if xb <= x + 0.001 { xb = x2 }   // float guard: always make progress
                let ya = curve(x).y
                let yb = xb >= segEnd ? y0 : curve(xb).y
                let dx = xb - x, dy = yb - ya
                let len = (dx * dx + dy * dy).squareRoot()
                if len > 0.01 {
                    out.append(Instance(center: SIMD2((x + xb) / 2, (ya + yb) / 2), size: SIMD2(len + 0.8, 1.6),
                                        color: wire, kind: Prim.rect, rot: atan2(dy, dx), extra: SIMD2(0.8, 0)))
                }
                x = xb
            }
            // Hooks.
            for s in 0...segs {
                out.append(Instance(center: SIMD2(left + Float(s) * segW, y0 - 1), size: SIMD2(4, 4),
                                    color: wire, kind: Prim.circle))
            }

            // Bulbs hang square to the wire and sway a touch in the wind.
            let spacing: Float = 32
            var i = 0
            var bx = left + spacing * 0.5
            while bx < left + width {
                let c = curve(bx)
                let id = k * 1000 + i
                let lv = lightLevel(id, t)
                let col = lightColor(i)
                let ang = atan(c.slope) + sin(t * 1.3 + Float(i) * 0.7) * 0.05 + wind * 0.0015
                let p = Painter(origin: Vec2(bx, c.y), angle: ang)
                p.add(&out, Prim.rect, 0, 2.5, 3.6, 4.6, SIMD4(0.10, 0.22, 0.12, 1), extra: SIMD2(1, 0.2))
                p.add(&out, Prim.bulb, 0, 9, 6.5, 11, SIMD4(col.x, col.y, col.z, 1), extra: SIMD2(lv, 0))
                p.add(&out, Prim.glow, 0, 9.5, 44, 44, SIMD4(col.x, col.y, col.z, 0.55 * lv))
                i += 1
                bx += spacing
            }
        }
    }
}

// MARK: - Fairy lights on windows (the light show)

extension World {
    func updateAudio(_ dt: Float) {
        if audio.beats != lastBeats {
            lastBeats = audio.beats
            beatPulse = 1
        }
        beatPulse *= exp(-dt * 7)
        if audio.live && audio.level > 0.04 { lastAudioSound = time }
    }

    /// True when the light show is following the music right now. Without
    /// audio (no permission, or silence for a few seconds) it twinkles instead.
    public var lightsFollowMusic: Bool {
        config.windowLights == .music && audio.live && time - lastAudioSound < 3
    }

    /// Brightness 0...1 of fairy light `i` on the windows.
    func windowLightLevel(_ i: Int, _ t: Float) -> Float {
        if lightsFollowMusic {
            // Everything breathes with the loudness; one group in three
            // flashes on each beat, and the group moves on every beat.
            let group = (i + lastBeats) % 3 == 0
            let v = 0.12 + 0.55 * audio.level + (group ? 0.7 : 0.18) * beatPulse
            return min(1, max(0, v))
        }
        // Gentle, slow twinkle.
        let h = World.hash(i, 23)
        let s = sin(t * (0.35 + h * 0.6) + h * 50)
        return 0.55 + 0.45 * s * s * (s > 0 ? 1 : 0.4)
    }

    /// Tiny lights strung along the visible top edge of every window, with a slight sag.
    func buildWindowLightInstances(_ out: inout [Instance], _ t: Float) {
        guard config.windowLights != .off else { return }
        let wire = SIMD4<Float>(0.08, 0.14, 0.10, 0.9)
        let spacing: Float = 16
        let swag: Float = 48
        var n = 0
        for s in windows {
            guard s.rect.w > 60 else { continue }
            var x = s.rect.minX + 8
            while x < s.rect.maxX - 6 {
                defer { x += spacing }
                guard let i = s.column(at: x), !s.occluded[i] else { continue }
                let u = (x - s.rect.minX).truncatingRemainder(dividingBy: swag) / swag
                let y = s.rect.minY + 2 + 3.5 * 4 * u * (1 - u)
                let lv = windowLightLevel(n, t)
                let c = lightColor(n)
                n += 1
                out.append(Instance(center: SIMD2(x, y - 0.5), size: SIMD2(spacing + 0.5, 1),
                                    color: wire, kind: Prim.rect))
                out.append(Instance(center: SIMD2(x, y + 1.5), size: SIMD2(20, 20),
                                    color: SIMD4(c.x, c.y, c.z, 0.65 * lv), kind: Prim.glow))
                out.append(Instance(center: SIMD2(x, y + 1.5), size: SIMD2(3.6, 3.6),
                                    color: SIMD4(c.x * (0.35 + 0.65 * lv) + 0.25 * lv,
                                                 c.y * (0.35 + 0.65 * lv) + 0.25 * lv,
                                                 c.z * (0.35 + 0.65 * lv) + 0.25 * lv, 1),
                                    kind: Prim.circle, extra: SIMD2(0, 0.4)))
            }
        }
    }
}
