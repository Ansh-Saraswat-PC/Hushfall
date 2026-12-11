import Foundation

/// Santa's sleigh. He flies in, slows to a hover over one of your windows, his
/// elves drop three snowballs that stack into a snowman, he leaves a present
/// beside it, and he flies off.
public struct Santa {
    public internal(set) var x: Float
    public internal(set) var y: Float
    public let dir: Float
    let y0: Float
    let exitX: Float
    /// Where he hovers: the sleigh's drop point is right above the target.
    let hoverX: Float
    var t: Float = 0
    var speed: Float = Santa.cruise
    var phase: Phase = .arriving
    var hoverTime: Float = 0
    var dropsDone = 0
    var sparkleTimer: Float = 0
    var dropping: Bool { phase == .hovering && dropsDone < 4 }

    enum Phase { case arriving, hovering, leaving }
    static let cruise: Float = 230
    /// Snowball sizes the elves drop, bottom first.
    static let snowman: [Float] = [15, 11.5, 8.5]
    /// The drop point, relative to the sleigh, in its direction of travel.
    static let dropOffset: Float = -2
}

enum PresentStyle {
    static let paper: [SIMD3<Float>] = [
        SIMD3(0.80, 0.12, 0.14), SIMD3(0.12, 0.52, 0.28), SIMD3(0.18, 0.36, 0.80), SIMD3(0.92, 0.88, 0.80),
    ]
    static let ribbon: [SIMD3<Float>] = [
        SIMD3(0.98, 0.82, 0.30), SIMD3(0.95, 0.95, 0.97), SIMD3(0.98, 0.82, 0.30), SIMD3(0.80, 0.12, 0.14),
    ]
    static let size = Vec2(24, 18)
}

extension World {
    /// Call Santa: he flies over a screen and builds a snowman on a window.
    public func callSanta() {
        guard santa == nil, !screens.isEmpty else { return }
        let k = min(screens.count - 1, Int(rnd() * Float(screens.count)))
        let sc = screens[k]
        let dir: Float = rnd() < 0.5 ? 1 : -1
        let y0 = sc.topY + 70 + rnd() * 40
        let start = dir > 0 ? sc.frame.minX - 260 : sc.frame.maxX + 260
        let exit = dir > 0 ? sc.frame.maxX + 300 : sc.frame.minX - 300

        // Pick a visible stretch of a window's top edge, roomy enough for a snowman.
        var target: Float?
        let candidates = windows.filter {
            $0.rect.maxX > sc.frame.minX + 60 && $0.rect.minX < sc.frame.maxX - 60
                && $0.rect.minY > y0 + 60 && $0.rect.w > 160 && $0.occluded.contains(false)
        }
        if !candidates.isEmpty {
            let w = candidates[min(candidates.count - 1, Int(rnd() * Float(candidates.count)))]
            let open = w.occluded.indices.filter {
                !w.occluded[$0] && w.columnX($0) > sc.frame.minX + 60 && w.columnX($0) < sc.frame.maxX - 60
                    && $0 > w.cells.count / 6 && $0 < w.cells.count * 5 / 6
            }
            if !open.isEmpty { target = w.columnX(open[min(open.count - 1, Int(rnd() * Float(open.count)))]) }
        }
        let tx = target ?? sc.frame.minX + sc.frame.w * (0.3 + rnd() * 0.4)
        santa = Santa(x: start, y: y0, dir: dir, y0: y0, exitX: exit, hoverX: tx - dir * Santa.dropOffset)
        events.append(.santaArrived)
    }

    func updateSanta(_ dt: Float) {
        if config.santaVisits && santa == nil && time > nextSantaVisit && !screens.isEmpty {
            nextSantaVisit = time + Double(60 * (20 + rnd() * 25))   // every 20–45 minutes
            callSanta()
        }
        guard var s = santa else { return }
        s.t += dt

        switch s.phase {
        case .arriving:
            // Glide in and ease to a stop over the target.
            let remaining = (s.hoverX - s.x) * s.dir
            if remaining <= 0.5 {
                s.x = s.hoverX
                s.speed = 0
                s.phase = .hovering
            } else {
                s.speed = min(Santa.cruise, max(25, Santa.cruise * remaining / 160))
                s.x += s.dir * min(s.speed * dt, remaining)
            }
        case .hovering:
            s.hoverTime += dt
            // The elves drop the snowman one ball at a time, then a present.
            let schedule: [Float] = [0.35, 1.15, 1.95, 2.5]
            if s.dropsDone < schedule.count && s.hoverTime >= schedule[s.dropsDone] {
                let drop = Vec2(s.x + s.dir * Santa.dropOffset, s.y + 18)
                if s.dropsDone < 3 {
                    let r = Santa.snowman[s.dropsDone]
                    addBody(.stack, at: Vec2(drop.x, drop.y + r), balls: [r])
                } else {
                    dropPresent(at: Vec2(drop.x - s.dir * 34, drop.y + 10), vx: 0)
                }
                s.dropsDone += 1
            }
            if s.hoverTime > 2.9 { s.phase = .leaving }
        case .leaving:
            s.speed = min(Santa.cruise, s.speed + 260 * dt)
            s.x += s.dir * s.speed * dt
        }
        // He bobs a little while he flies, and hangs steady while the elves work.
        let bob: Float = s.phase == .hovering ? 3 : 12
        s.y = s.y0 + sin(s.t * 1.7) * bob

        // A trail of sparkles.
        s.sparkleTimer -= dt
        if s.sparkleTimer <= 0 {
            s.sparkleTimer = s.phase == .hovering ? 0.08 : 0.03
            let gold = rnd() < 0.6
            particles.append(Particle(p: Vec2(s.x - s.dir * (40 + rnd() * 20), s.y + 10 + rnd() * 10),
                                      v: Vec2(-s.dir * 20 + (rnd() - 0.5) * 30, (rnd() - 0.5) * 20),
                                      r: 0.8 + rnd() * 0.9, phase: rnd() * 6.28, alpha: 1, kind: .sparkle,
                                      life: 1.2 + rnd(), tint: gold ? SIMD3(1, 0.85, 0.4) : SIMD3(0.85, 0.92, 1)))
        }
        let gone = s.phase == .leaving && (s.dir > 0 ? s.x > s.exitX : s.x < s.exitX)
        santa = gone ? nil : s
    }

    // MARK: Presents

    /// A wrapped present, falling from `p` (its centre). It's a free body.
    @discardableResult
    func dropPresent(at p: Vec2, vx: Float) -> Int {
        let presents = bodies.filter { $0.kind == .present }
        if presents.count >= 6, let oldest = presents.first {
            bodies.removeAll { $0.id == oldest.id }
        }
        let id = addBody(.present, at: Vec2(p.x, p.y + PresentStyle.size.y / 2), vel: Vec2(vx, -40))
        if let k = bodies.firstIndex(where: { $0.id == id }) { bodies[k].angVel = (rnd() - 0.5) * 5 }
        return id
    }

    public var presents: [Body] { bodies.filter { $0.kind == .present } }

    /// Which wrapped, landed present (if any) is under this point.
    public func present(at q: Vec2) -> Int? {
        guard let id = body(at: q), let b = body(id: id), b.kind == .present, b.landedOnce,
              b.opened == nil else { return nil }
        return id
    }

    /// Unwrap a present: the lid pops, sparkles burst out, and the app shows a surprise.
    @discardableResult
    public func openPresent(id: Int) -> Bool {
        guard let k = bodies.firstIndex(where: { $0.id == id && $0.kind == .present }),
              bodies[k].opened == nil else { return false }
        bodies[k].opened = 0
        bodies[k].grabbed = false
        let c = bodies[k].pos - Vec2(0, PresentStyle.size.y / 2)
        for _ in 0..<46 {
            let a = rnd() * Float.pi * 2, sp = 60 + rnd() * 160
            let col = PresentStyle.paper[Int(rnd() * 4) % 4]
            let tint = rnd() < 0.5 ? SIMD3<Float>(1, 0.85, 0.4) : col + SIMD3(0.2, 0.2, 0.2)
            particles.append(Particle(p: c, v: Vec2(cos(a) * sp, sin(a) * sp - 120), r: 0.9 + rnd(),
                                      phase: rnd() * 6.28, alpha: 1, kind: .sparkle, life: 1 + rnd() * 0.8,
                                      tint: tint))
        }
        events.append(.presentOpened(id: id, at: c))
        return true
    }

    func surfaceForAnchor(_ id: Int) -> Surface? {
        if let w = byID[id] { return w }
        return floors.first { $0.id == id }
    }

    func drawPresent(_ b: Body, _ out: inout [Instance]) {
        let paper = PresentStyle.paper[b.style], rib = PresentStyle.ribbon[b.style]
        let open = b.opened ?? 0
        let fade = max(0, 1 - open / 1.4)
        let w = PresentStyle.size.x, h = PresentStyle.size.y
        let center = b.pos - Vec2(0, h / 2)
        let p = Painter(origin: center, angle: b.angle)
        let pc = SIMD4(paper.x, paper.y, paper.z, fade), rc = SIMD4(rib.x, rib.y, rib.z, fade)
        p.add(&out, Prim.rect, 0, 1.5, w, h - 3, pc, extra: SIMD2(2, 0.35))                    // box
        p.add(&out, Prim.rect, 0, 1.5, 4, h - 3, rc, extra: SIMD2(0.5, 0.2))                    // ribbon
        p.add(&out, Prim.rect, 0, 3, w, 3.5, rc, extra: SIMD2(0.5, 0.2))
        if b.opened != nil {
            p.add(&out, Prim.glow, 0, -2, 70, 70, SIMD4(1, 0.85, 0.45, 0.9 * fade))
        }
        // The lid flies up and spins away when opened.
        let lp = Painter(origin: center + Vec2(open * 30, -open * 140 + open * open * 60), angle: b.angle + open * 3)
        lp.add(&out, Prim.rect, 0, -h / 2 + 1, w + 3, 5, pc, extra: SIMD2(1.5, 0.3))           // lid
        lp.add(&out, Prim.rect, 0, -h / 2 + 1, 4, 5, rc, extra: SIMD2(0.5, 0))
        lp.add(&out, Prim.circle, -4, -h / 2 - 3, 7, 6, rc, extra: SIMD2(0, 0.4))            // bow
        lp.add(&out, Prim.circle, 4, -h / 2 - 3, 7, 6, rc, extra: SIMD2(0, 0.4))
        lp.add(&out, Prim.circle, 0, -h / 2 - 2, 3.5, 3.5, rc * SIMD4(0.85, 0.85, 0.85, 1))
    }
}

/// Santa's sleigh and team, in local points (origin at the sleigh, y down, facing right).
enum SleighShape {
    /// Behind the riders: runners, the high back and the sack of presents.
    static let behind: [Part] = [
        P(Prim.rect, -4, 13, 64, 2.6, 0.95, 0.76, 0.28, ex: 1.3),                       // runner
        P(Prim.rect, 31.9, 11.9, 4.7, 2.4, 0.95, 0.76, 0.28, rot: -0.305, ex: 1.2),
        P(Prim.rect, 34.9, 9.8, 4.7, 2.4, 0.95, 0.76, 0.28, rot: -0.916, ex: 1.2),
        P(Prim.rect, 36.2, 6.3, 4.7, 2.4, 0.95, 0.76, 0.28, rot: -1.527, ex: 1.2),
        P(Prim.rect, 35.2, 2.7, 4.7, 2.4, 0.95, 0.76, 0.28, rot: -2.138, ex: 1.2),
        P(Prim.rect, 32.4, 0.3, 4.7, 2.4, 0.95, 0.76, 0.28, rot: -2.749, ex: 1.2),
        P(Prim.rect, 28.7, -0.1, 4.7, 2.4, 0.95, 0.76, 0.28, rot: 2.923, ex: 1.2),
        P(Prim.rect, 25.4, 1.8, 4.7, 2.4, 0.95, 0.76, 0.28, rot: 2.313, ex: 1.2),
        P(Prim.rect, 23.9, 5.2, 4.7, 2.4, 0.95, 0.76, 0.28, rot: 1.702, ex: 1.2),
        P(Prim.rect, -20, 8, 2.4, 10, 0.95, 0.76, 0.28, ex: 1),                           // struts
        P(Prim.rect, 0, 8, 2.4, 10, 0.95, 0.76, 0.28, ex: 1),
        P(Prim.rect, 18, 8, 2.4, 10, 0.95, 0.76, 0.28, ex: 1),
        P(Prim.trap, -24, -12, 12, 34, 0.78, 0.09, 0.11, ex: 1.3, ey: -4),                 // high back
        P(Prim.circle, -29, -30, 12, 12, 0.78, 0.09, 0.11, ey: 0.3),                      // back scroll
        P(Prim.circle, -29, -30, 5, 5, 0.95, 0.76, 0.28),
        P(Prim.circle, -15, -18, 24, 22, 0.55, 0.36, 0.20, ey: 0.3),                      // sack
        P(Prim.rect, -14, -29, 7, 3, 0.36, 0.22, 0.12, ex: 1),                            // sack tie
        P(Prim.rect, -9, -31, 8, 8, 0.12, 0.52, 0.28, rot: 0.2, ex: 1, ey: 0.2),          // presents peeking out
        P(Prim.rect, -9, -31, 8, 1.6, 0.98, 0.82, 0.30, rot: 0.2),
        P(Prim.rect, -20, -32, 7, 7, 0.18, 0.36, 0.80, rot: -0.3, ex: 1, ey: 0.2),
        P(Prim.rect, -20, -32, 1.6, 7, 0.95, 0.95, 0.97, rot: -0.3),
    ]
    /// Santa himself.
    static let santa: [Part] = [
        P(Prim.circle, 8, -16, 20, 22, 0.80, 0.10, 0.12, ey: 0.25),                       // coat
        P(Prim.rect, 8, -12, 19, 3, 0.10, 0.08, 0.07, ex: 0.8),                           // belt
        P(Prim.rect, 12, -12, 4, 4, 0.95, 0.76, 0.28, ex: 0.6),                           // buckle
        P(Prim.rect, 8, -24, 3, 12, 0.97, 0.97, 0.98, ex: 1.2),                           // coat trim
        P(Prim.rect, 17, -17, 12, 5, 0.80, 0.10, 0.12, rot: -0.35, ex: 2.5),              // arm
        P(Prim.circle, 22, -19, 4, 6, 0.97, 0.97, 0.98),                                  // cuff
        P(Prim.circle, 24.5, -19.5, 5, 5, 0.10, 0.10, 0.11),                              // glove
        P(Prim.circle, 11, -29, 10, 10, 1.00, 0.80, 0.68),                                // face
        P(Prim.circle, 12, -23.5, 12, 11, 0.97, 0.97, 0.98, ey: 0.15),                    // beard
        P(Prim.circle, 14, -27, 8, 3.2, 0.97, 0.97, 0.98),                                // moustache
        P(Prim.circle, 15.5, -29, 3, 3, 0.96, 0.60, 0.55),                                // nose
        P(Prim.circle, 13, -31.5, 1.4, 1.4, 0.10, 0.08, 0.07),                            // eye
        P(Prim.triangle, 8, -39, 13, 14, 0.80, 0.10, 0.12, rot: 0.5),                     // hat
        P(Prim.rect, 10, -34, 14, 3.5, 0.97, 0.97, 0.98, ex: 1.7),                        // hat brim
        P(Prim.circle, 14.5, -45, 5, 5, 0.97, 0.97, 0.98),                                // bobble
    ]
    /// In front of the riders: the sleigh's curved body and its gold trim.
    static let front: [Part] = [
        P(Prim.trap, 2, -2, 52, 22, 0.78, 0.09, 0.11, ex: 1.15, ey: 4),                    // body
        P(Prim.circle, 30, -8, 18, 18, 0.78, 0.09, 0.11, ey: 0.25),                       // front scroll
        P(Prim.circle, 30, -8, 10, 10, 0.60, 0.06, 0.08),
        P(Prim.circle, 30, -8, 4, 4, 0.95, 0.76, 0.28),
        P(Prim.rect, 4, -12, 56, 2.4, 0.95, 0.76, 0.28, ex: 1.2),                         // gold trim
        P(Prim.rect, 2, 7.5, 50, 2, 0.95, 0.76, 0.28, ex: 1),
        P(Prim.circle, -10, -3, 3, 3, 0.95, 0.76, 0.28),                                  // filigree
        P(Prim.circle, 2, -3, 4, 4, 0.95, 0.76, 0.28),
        P(Prim.circle, 14, -3, 3, 3, 0.95, 0.76, 0.28),
    ]
}

enum ReindeerShape {
    /// Positions of the team, ahead of the sleigh.
    static let team: [Float] = [70, 106, 142, 178]
    /// Body, head and antlers, around the reindeer's middle.
    static let body: [Part] = [
        P(Prim.circle, -14, -3, 5, 4, 0.97, 0.97, 0.98),                                  // tail
        P(Prim.circle, 0, 0, 28, 13, 0.56, 0.37, 0.21, ey: 0.3),                          // body
        P(Prim.circle, 1, 3.5, 20, 5, 0.74, 0.58, 0.40),                                  // belly
        P(Prim.circle, 11, -1, 10, 11, 0.56, 0.37, 0.21, ey: 0.2),                        // chest
        P(Prim.trap, 14, -8, 8, 12, 0.56, 0.37, 0.21, ex: 0.75, ey: 3),                    // neck
        P(Prim.circle, 19, -15, 10, 8, 0.56, 0.37, 0.21, rot: 0.3, ey: 0.2),              // head
        P(Prim.circle, 24, -13, 7, 5, 0.72, 0.56, 0.40, rot: 0.3),                        // muzzle
        P(Prim.circle, 15, -19, 5, 2.5, 0.50, 0.32, 0.18, rot: -0.6),                     // ear
        P(Prim.circle, 19.5, -16, 1.6, 1.6, 0.10, 0.08, 0.07),                            // eye
        P(Prim.rect, 16, -24, 1.8, 10, 0.80, 0.68, 0.48, rot: -0.3, ex: 0.9),             // antlers
        P(Prim.rect, 13, -27, 1.4, 5, 0.80, 0.68, 0.48, rot: -0.9, ex: 0.7),
        P(Prim.rect, 18.5, -27.5, 1.4, 5, 0.80, 0.68, 0.48, rot: 0.5, ex: 0.7),
        P(Prim.rect, 20, -23, 1.6, 9, 0.80, 0.68, 0.48, rot: 0.25, ex: 0.8),
        P(Prim.rect, 22.5, -26, 1.3, 4, 0.80, 0.68, 0.48, rot: 0.9, ex: 0.6),
        P(Prim.rect, -2, -6, 12, 3, 0.80, 0.10, 0.12, ex: 1),                             // saddle pad
        P(Prim.rect, -2, -4.6, 12, 1, 0.95, 0.76, 0.28),
        P(Prim.rect, 11, -3, 3, 12, 0.80, 0.10, 0.12, rot: 0.25, ex: 1),                  // collar
        P(Prim.circle, 12, 3, 3, 3, 0.95, 0.76, 0.28, ey: 0.6),                           // bell
    ]
    static let hips: [(x: Float, front: Bool)] = [(-9, false), (-5, false), (7, true), (10, true)]
    static let nose = Vec2(27.5, -12)
}

extension World {
    /// One leg in two segments, swinging at the hip and folding at the knee.
    private func leg(_ p: Painter, hip: Vec2, swing: Float, fold: Float, _ out: inout [Instance]) {
        let brown = SIMD4<Float>(0.52, 0.34, 0.19, 1)
        let (s1, c1) = (sin(swing), cos(swing))
        let knee = Vec2(hip.x - s1 * 7, hip.y + c1 * 7)
        p.add(&out, Prim.trap, (hip.x + knee.x) / 2, (hip.y + knee.y) / 2, 2.4, 7.5, brown,
              rot: swing, extra: SIMD2(1.4, 0))
        let a2 = swing + fold
        let (s2, c2) = (sin(a2), cos(a2))
        let hoof = Vec2(knee.x - s2 * 7, knee.y + c2 * 7)
        p.add(&out, Prim.rect, (knee.x + hoof.x) / 2, (knee.y + hoof.y) / 2, 1.8, 7.5, brown,
              rot: a2, extra: SIMD2(0.9, 0))
        p.add(&out, Prim.circle, hoof.x, hoof.y, 3, 2.2, SIMD4(0.15, 0.11, 0.08, 1), rot: a2)
    }

    func buildSantaInstances(_ out: inout [Instance], _ t: Float) {
        guard let s = santa else { return }
        let p = Painter(origin: Vec2(s.x, s.y), mirror: s.dir)
        let tan = SIMD4<Float>(0.78, 0.66, 0.45, 1)

        // The team, galloping out of step, Rudolph leading.
        for (n, rx) in ReindeerShape.team.enumerated() {
            let ph = Float(n) * 0.9
            let stride = s.t * 12 + ph
            let rp = Painter(origin: Vec2(s.x + s.dir * rx, s.y - 6 + sin(stride) * 2), mirror: s.dir)
            for hip in ReindeerShape.hips {
                // Front and back pairs reach and push in opposite phase; knees fold as a leg comes forward.
                let g = sin(stride + (hip.front ? 0 : Float.pi))
                leg(rp, hip: Vec2(hip.x, 3), swing: -g * 0.65, fold: hip.front ? max(0, g) * 1.1 : -max(0, -g) * 0.9, &out)
            }
            for part in ReindeerShape.body {
                rp.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
            }
            let nose = ReindeerShape.nose
            if n == ReindeerShape.team.count - 1 {
                let glow = 0.75 + 0.25 * sin(t * 6)
                rp.add(&out, Prim.glow, nose.x, nose.y, 40, 40, SIMD4(1, 0.15, 0.1, 0.9 * glow))
                rp.add(&out, Prim.circle, nose.x, nose.y, 4.5, 4.5, SIMD4(1, 0.15, 0.12, 1), extra: SIMD2(0, 0.6))
            } else {
                rp.add(&out, Prim.circle, nose.x, nose.y, 3, 2.6, SIMD4(0.12, 0.09, 0.07, 1))
            }
        }
        // Reins from Santa's hands to the lead pair.
        let hand = Vec2(24, -19)
        for rx in [ReindeerShape.team[0], ReindeerShape.team[3]] {
            let to = Vec2(rx + 12, -8 + sin(s.t * 12) * 2)
            let d = to - hand
            p.add(&out, Prim.rect, (hand.x + to.x) / 2, (hand.y + to.y) / 2, d.length, 1.2, tan,
                  rot: atan2(d.y, d.x), extra: SIMD2(0.6, 0))
        }

        for part in SleighShape.behind {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        // Two elves riding along behind Santa: green tunics, pointy hats, waving.
        let elfGreen = SIMD4<Float>(0.16, 0.58, 0.30, 1), skin = SIMD4<Float>(1, 0.82, 0.70, 1)
        let white = SIMD4<Float>(0.97, 0.97, 0.98, 1), dark = SIMD4<Float>(0.10, 0.08, 0.07, 1)
        for (k, ex) in [Float(-14), -4].enumerated() {
            let lean: Float = s.dropping && k == 1 ? 0.35 : 0
            let ep = Painter(origin: Vec2(s.x + s.dir * ex, s.y - 13), mirror: s.dir, angle: s.dir * lean)
            let wave = sin(s.t * 9 + Float(k) * 2) * 0.5
            ep.add(&out, Prim.circle, 0, 0, 9, 10, elfGreen, extra: SIMD2(0, 0.2))                  // tunic
            ep.add(&out, Prim.rect, 4, -3, 7, 2.4, elfGreen, rot: -1.0 + wave, extra: SIMD2(1, 0))  // waving arm
            ep.add(&out, Prim.circle, 0, -8, 7, 7, skin)                                               // face
            ep.add(&out, Prim.circle, 3.6, -8.5, 2.4, 3.2, skin)                                       // pointed ear
            ep.add(&out, Prim.triangle, -0.5, -15, 8, 9, SIMD4(0.82, 0.12, 0.14, 1), rot: -0.35)    // hat
            ep.add(&out, Prim.circle, -3.5, -19, 3, 3, white)                                         // bobble
            ep.add(&out, Prim.circle, 1.6, -8.5, 1.2, 1.2, dark)                                      // eye
        }
        for part in SleighShape.santa + SleighShape.front {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
    }
}
