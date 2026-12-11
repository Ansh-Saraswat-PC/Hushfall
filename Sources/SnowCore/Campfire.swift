import Foundation

/// An open campfire by the Dock: a teepee of logs burning inside a ring of
/// stones. Its heat rises, so snow on windows above and near it slowly melts
/// and drips, and flakes that drift into the flames fizzle out.
public struct Campfire {
    /// Centre of the fire, on the ground line.
    public internal(set) var base: Vec2
    let floorID: Int
    var emberTimer: Float = 0
    var smokeTimer: Float = 0
    var lit: Float = 0          // fades in when lit
}

enum CampfireShape {
    static let heatReach: Float = 260          // horizontal spread of the heat
    static let heatRise: Float = 720           // how far above it still melts snow
    static let flameBase: Float = -10
    /// Drawn a quarter larger than its table, so it reads well beside the Dock.
    static let scale: Float = 1.25
    /// Centre of the hottest part, for fizzling flakes.
    static let core = Vec2(0, -36)

    /// Bare, thawed ground and the back of the stone ring.
    static let behind: [Part] = [
        P(Prim.circle, 0, -1, 176, 14, 0.24, 0.17, 0.12),                               // thawed earth
        P(Prim.circle, 0, -3, 120, 8, 0.15, 0.10, 0.08),                                // ash
        P(Prim.circle, -46, -9, 18, 11, 0.40, 0.40, 0.43, ey: 0.3),                     // back stones
        P(Prim.circle, -28, -10, 20, 12, 0.44, 0.44, 0.47, ey: 0.3),
        P(Prim.circle, -9, -10, 17, 11, 0.38, 0.38, 0.41, ey: 0.3),
        P(Prim.circle, 9, -10, 19, 12, 0.43, 0.42, 0.45, ey: 0.3),
        P(Prim.circle, 27, -10, 18, 11, 0.40, 0.40, 0.43, ey: 0.3),
        P(Prim.circle, 45, -9, 20, 12, 0.45, 0.45, 0.48, ey: 0.3),
        P(Prim.rect, -15.5, -35.0, 72.2, 8, 0.38, 0.24, 0.13, rot: -1.033, ex: 4.0, ey: 0.2),
        P(Prim.rect, -6.2, -50.5, 36.1, 7, 0.14, 0.09, 0.07, rot: -1.033, ex: 3.5),
        P(Prim.rect, -13.7, -38.1, 4.8, 6, 1.0, 0.45, 0.12, a: 0.85, rot: 0.538, ex: 1),
        P(Prim.rect, 15.5, -35.0, 72.2, 8, 0.44, 0.28, 0.15, rot: -2.109, ex: 4.0, ey: 0.2),
        P(Prim.rect, 6.2, -50.5, 36.1, 7, 0.14, 0.09, 0.07, rot: -2.109, ex: 3.5),
        P(Prim.rect, 13.7, -38.1, 4.8, 6, 1.0, 0.45, 0.12, a: 0.85, rot: -0.538, ex: 1),
        P(Prim.circle, 0, -7, 56, 10, 1.00, 0.40, 0.10),                                // bed of coals
        P(Prim.circle, -10, -8, 14, 6, 1.00, 0.70, 0.25),
        P(Prim.circle, 12, -7, 12, 5, 1.00, 0.62, 0.20),
    ]

    /// Base logs, the front of the teepee and the front of the stone ring, over the flames.
    static let inFront: [Part] = [
        P(Prim.rect, -14, -6, 66, 10, 0.40, 0.25, 0.13, rot: 0.10, ex: 5, ey: 0.3),     // base logs
        P(Prim.rect, 16, -7, 62, 10, 0.46, 0.29, 0.15, rot: -0.12, ex: 5, ey: 0.3),
        P(Prim.circle, -46.5, -9.3, 7, 10, 0.80, 0.60, 0.38),                           // cut ends
        P(Prim.circle, -46.5, -9.3, 3.5, 5, 0.62, 0.44, 0.26),
        P(Prim.circle, 46.5, -10.7, 7, 10, 0.80, 0.60, 0.38),
        P(Prim.circle, 46.5, -10.7, 3.5, 5, 0.62, 0.44, 0.26),
        P(Prim.rect, -8.0, -30.0, 62.6, 9, 0.44, 0.28, 0.15, rot: -1.107, ex: 4.5, ey: 0.2),
        P(Prim.rect, -1.0, -44.0, 31.3, 8, 0.14, 0.09, 0.07, rot: -1.107, ex: 4.0),
        P(Prim.rect, -6.6, -32.8, 5.4, 7, 1.0, 0.45, 0.12, a: 0.85, rot: 0.464, ex: 1),
        P(Prim.rect, 9.0, -30.0, 63.5, 9, 0.38, 0.24, 0.13, rot: -2.063, ex: 4.5, ey: 0.2),
        P(Prim.rect, 1.5, -44.0, 31.8, 8, 0.14, 0.09, 0.07, rot: -2.063, ex: 4.0),
        P(Prim.rect, 7.5, -32.8, 5.4, 7, 1.0, 0.45, 0.12, a: 0.85, rot: -0.492, ex: 1),
        P(Prim.circle, -62, -6, 24, 15, 0.52, 0.52, 0.55, ey: 0.35),                    // front stones
        P(Prim.circle, -41, -5, 21, 13, 0.47, 0.46, 0.50, ey: 0.35),
        P(Prim.circle, -21, -4, 19, 10, 0.55, 0.54, 0.57, ey: 0.35),
        P(Prim.circle, -2, -4, 20, 9, 0.49, 0.49, 0.52, ey: 0.35),
        P(Prim.circle, 18, -4, 21, 10, 0.53, 0.52, 0.56, ey: 0.35),
        P(Prim.circle, 39, -5, 20, 13, 0.46, 0.46, 0.49, ey: 0.35),
        P(Prim.circle, 60, -6, 24, 15, 0.51, 0.50, 0.54, ey: 0.35),
    ]

    /// Flame tongues: x, height, width. Big outer licks first, the hot core last.
    static let flames: [(x: Float, h: Float, w: Float)] = [
        (-22, 46, 22), (20, 50, 22), (-8, 78, 28), (9, 72, 26), (0, 92, 30),
        (-15, 40, 14), (15, 44, 14), (-4, 60, 14), (5, 56, 13), (0, 48, 11),
    ]
}

extension World {
    func updateCampfire(_ dt: Float) {
        if !config.campfireOn {
            campfire = nil
            return
        }
        guard let floor = floors.first, let sc = screens.first else { return }
        let x = sc.frame.minX + max(130, sc.frame.w * 0.1)
        if campfire == nil || campfire!.floorID != floor.id {
            campfire = Campfire(base: Vec2(x, floor.rect.minY), floorID: floor.id)
        }
        guard var fire = campfire else { return }
        fire.base = Vec2(x, floor.rect.minY)
        fire.lit = min(1, fire.lit + dt * 0.8)

        // Sparks and embers.
        fire.emberTimer -= dt
        while fire.emberTimer <= 0 {
            fire.emberTimer += 0.04 + rnd() * 0.09
            let hot = rnd()
            particles.append(Particle(
                p: fire.base + Vec2((rnd() - 0.5) * 34, -26 - rnd() * 34),
                v: Vec2((rnd() - 0.5) * 40, -70 - rnd() * 110), r: 0.5 + rnd() * 0.7, phase: rnd() * 6.28,
                alpha: 1, kind: .ember, life: 1.0 + rnd() * 1.8,
                tint: SIMD3(1, 0.45 + 0.4 * hot, 0.1 + 0.15 * hot)))
        }
        // A lazy plume of wood smoke.
        fire.smokeTimer -= dt
        if fire.smokeTimer <= 0 {
            fire.smokeTimer = 0.12 + rnd() * 0.1
            particles.append(Particle(p: fire.base + Vec2((rnd() - 0.5) * 14, -118 - rnd() * 10),
                                      v: Vec2(wind * 0.3 + (rnd() - 0.5) * 10, -30 - rnd() * 18),
                                      r: 4 + rnd() * 2, phase: 0, alpha: 0.16 * fire.lit, kind: .smoke,
                                      life: 3.2, tint: SIMD3(0.62, 0.62, 0.66)))
        }
        campfire = fire
    }

    /// Heat on a point: strongest right above the fire, fading sideways and with height.
    func heat(at p: Vec2) -> Float {
        guard let fire = campfire else { return 0 }
        let dx = (p.x - fire.base.x) / CampfireShape.heatReach
        let rise = fire.base.y - p.y            // positive above the fire
        guard rise > -40 else { return 0 }
        let vertical = max(0, 1 - rise / CampfireShape.heatRise)
        return exp(-dx * dx) * vertical * fire.lit
    }

    func meltByFire(_ s: Surface, _ dt: Float) {
        guard let fire = campfire else { return }
        // Quick reject: surfaces nowhere near the fire.
        let reach = CampfireShape.heatReach * 2.2
        guard s.rect.maxX > fire.base.x - reach, s.rect.minX < fire.base.x + reach else { return }
        if s.isFloor {
            // Keep a thawed clearing around the fire.
            for i in 0..<s.cells.count where s.cells[i] > 0 {
                let dx = abs(s.columnX(i) - fire.base.x)
                if dx < 100 { s.cells[i] = max(0, s.cells[i] - (100 - dx) * 0.2 * dt) }
            }
            return
        }
        var water: Float = 0
        for i in 0..<s.cells.count where s.cells[i] > 0 {
            let h = heat(at: Vec2(s.columnX(i), s.rect.minY))
            guard h > 0.01 else { continue }
            let m = min(s.cells[i], 0.6 * h * dt)
            s.cells[i] -= m
            water += m
        }
        s.meltWater += water * cellW
    }

    /// Flakes that drift into the flames fizzle with a wisp of steam.
    func fireMelts(_ p: Particle) -> Bool {
        guard let fire = campfire else { return false }
        let d = p.p - (fire.base + CampfireShape.core * CampfireShape.scale)
        guard abs(d.x) < 34 && abs(d.y) < 40 else { return false }
        if rnd() < 0.3 {
            particles.append(Particle(p: p.p, v: Vec2(0, -25), r: 1.5, phase: 0, alpha: 0.18,
                                      kind: .smoke, life: 1.2, tint: SIMD3(0.92, 0.94, 0.97)))
        }
        return true
    }

    func buildCampfireInstances(_ out: inout [Instance], _ t: Float) {
        guard let fire = campfire else { return }
        let p = Painter(origin: fire.base, scale: CampfireShape.scale)
        let lit = fire.lit
        let flicker = 0.85 + 0.1 * sin(t * 9.3) + 0.05 * sin(t * 23.7)

        // Firelight: a warm wash over the scene, and a pool of light on the snow.
        p.add(&out, Prim.glow, 0, -50, 480, 380, SIMD4(1, 0.52, 0.16, 0.30 * flicker * lit))
        p.add(&out, Prim.glow, 0, -2, 340, 56, SIMD4(1, 0.60, 0.25, 0.55 * flicker * lit))

        for part in CampfireShape.behind {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        p.add(&out, Prim.glow, 0, -28, 130, 100, SIMD4(1, 0.5, 0.15, 0.9 * flicker * lit))

        // The flames: every tongue breathes and leans on its own rhythm.
        let lean = wind * 0.0006
        for (i, f) in CampfireShape.flames.enumerated() {
            let fi = Float(i)
            let k = 0.72 + 0.2 * sin(t * 6.3 + fi * 1.7) + 0.12 * sin(t * 11.7 + fi * 2.9)
                + 0.06 * sin(t * 23.1 + fi * 4.1)
            let h = f.h * k * lit
            let sway = sin(t * 3.1 + fi * 1.3) * 0.10 + lean
            let x = f.x + sin(t * 4.3 + fi) * 1.5
            p.add(&out, Prim.flame, x - sway * h * 0.3, CampfireShape.flameBase - h / 2, f.w, h,
                  SIMD4(1, 0.55, 0.12, 1), rot: sway)
        }

        for part in CampfireShape.inFront {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        // Coals glowing through the gaps between the stones.
        for (i, x) in [Float(-30), -11, 8, 28].enumerated() {
            let g = 0.55 + 0.45 * sin(t * 3.7 + Float(i) * 2.1)
            p.add(&out, Prim.glow, x, -6, 22, 12, SIMD4(1, 0.45, 0.1, 0.8 * g * lit))
        }
    }
}
