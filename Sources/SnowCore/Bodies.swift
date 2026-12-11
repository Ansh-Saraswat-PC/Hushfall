import Foundation

/// What a free body is.
public enum BodyKind: Equatable {
    /// One to three snowballs stacked up. One is a snowball (it rolls), three
    /// is a snowman.
    case stack
    case tree
    case present
}

/// A free object in the world: the tree, a snowball or snowman, a present.
/// Nothing is glued to a window. A body rests on whatever is under it and
/// friction carries it along when that moves. Inertia means a sudden jerk
/// leaves it behind and a window flicked upward throws it into the air. It
/// falls, bounces and lands under gravity, collides with other bodies, and
/// can be picked up and thrown with the mouse.
public struct Body {
    public let id: Int
    public let kind: BodyKind
    /// Bottom centre, where it touches the ground, in global points.
    public internal(set) var pos: Vec2
    /// World velocity, points per second.
    public internal(set) var vel: Vec2 = .zero
    /// Lean or tumble, radians.
    public internal(set) var angle: Float = 0
    var angVel: Float = 0
    /// Ball radii, bottom first (stacks only).
    public internal(set) var balls: [Float] = []
    /// The surface it is resting on, if any. Contact, not attachment.
    public internal(set) var support: Int?
    /// Where it sits along that surface, from its left edge.
    var localX: Float = 0
    /// The support's velocity last step (to feel its jolts).
    var supportVel = Vec2.zero
    public internal(set) var grabbed = false
    var grabOffset = Vec2.zero
    /// Squash-and-recover after a landing or a new ball.
    var settle: Float = 0
    /// Roll angle of a lone snowball.
    var spin: Float = 0
    /// Present wrapping style.
    var style = 0
    /// Seconds since a present was opened; nil while still wrapped.
    public internal(set) var opened: Float?
    /// Snow lying on the tree's branches, 0...1.
    public internal(set) var snow: Float = 0
    var landedOnce = false
    /// Seconds before this ball may stack (pieces of a toppled snowman don't
    /// instantly re-stack in mid-air).
    var noStack: Float = 0

    public var isResting: Bool { support != nil && !grabbed }
    public var isAirborne: Bool { support == nil && !grabbed }
    public var complete: Bool { kind == .stack && balls.count >= 3 }
    var isLoneBall: Bool { kind == .stack && balls.count == 1 }

    var halfWidth: Float {
        switch kind {
        case .stack: return balls.first ?? World.minBall
        case .tree: return 40
        case .present: return 12
        }
    }

    var height: Float {
        switch kind {
        case .stack: return balls.reduce(0) { $0 + $1 * 1.7 }
        case .tree: return 118
        case .present: return 22
        }
    }

    var mass: Float {
        switch kind {
        case .stack: return balls.reduce(0) { $0 + $1 * $1 }
        case .tree: return 2500
        case .present: return 150
        }
    }

    /// Rolling resistance for a lone ball (it rolls a long way); a firm grip
    /// for everything else, so a normal drag carries it and only a real jerk
    /// leaves it behind.
    var friction: Float { isLoneBall ? 0.12 : 2.5 }
    var restitution: Float { isLoneBall ? 0.3 : (kind == .present ? 0.25 : 0.12) }

    /// Centres of each ball, bottom first, relative to `pos`, upright.
    func ballOffsets() -> [Float] {
        var y: Float = 0
        var out: [Float] = []
        for (n, r) in balls.enumerated() {
            y -= r * (n == 0 ? 0.92 : 0.85)
            out.append(y)
            y -= r * 0.85
        }
        return out
    }

    /// Circles approximating the body, in global points, for collisions.
    func circles() -> [(c: Vec2, r: Float)] {
        let cs = cos(angle), sn = sin(angle)
        func at(_ dy: Float) -> Vec2 { Vec2(pos.x - dy * sn, pos.y + dy * cs) }
        switch kind {
        case .stack:
            return zip(ballOffsets(), balls).map { (c: at($0.0), r: $0.1) }
        case .tree:
            return [(c: at(-30), r: 32), (c: at(-75), r: 20)]
        case .present:
            return [(c: at(-10), r: 12)]
        }
    }

    func contains(_ p: Vec2) -> Bool {
        abs(p.x - pos.x) <= halfWidth + 6 && p.y >= pos.y - height - 8 && p.y <= pos.y + 6
    }
}

extension World {
    static let maxBodies = 24
    /// A stack hit faster than this falls apart. The bowling "strike".
    static let strikeSpeed: Float = 200
    /// A stack landing harder than this falls apart. The catapult's "landing 0/10".
    static let breakingImpact: Float = 750
    /// How much faster than its surface a body must be moving upward to leave
    /// it. Ordinary drags never get there; a flick of the window does.
    static let liftOff: Float = 250

    // MARK: Creating bodies

    @discardableResult
    func addBody(_ kind: BodyKind, at pos: Vec2, vel: Vec2 = .zero, balls: [Float] = [],
                 restingOn s: Surface? = nil) -> Int {
        if bodies.count >= World.maxBodies,
           let k = bodies.firstIndex(where: { $0.kind != .tree && !$0.grabbed }) {
            bodies.remove(at: k)
        }
        var b = Body(id: nextBodyID, kind: kind, pos: pos)
        nextBodyID += 1
        b.vel = vel
        b.balls = balls
        b.style = b.id % PresentStyle.paper.count
        if let s {
            b.support = s.id
            b.localX = pos.x - s.rect.minX
            b.supportVel = s.velocity
            b.vel = s.velocity
            b.landedOnce = true
        }
        bodies.append(b)
        return b.id
    }

    public func body(id: Int) -> Body? { bodies.first { $0.id == id } }

    /// The topmost body under a point (what a click would pick up).
    public func body(at p: Vec2) -> Int? {
        for b in bodies.reversed() where b.opened == nil && b.contains(p) {
            if isHidden(b) { continue }
            return b.id
        }
        return nil
    }

    /// Resting on a window's top edge where another window is in front: hidden.
    func isHidden(_ b: Body) -> Bool {
        guard let sid = b.support, let s = surfaceForAnchor(sid), !s.isFloor,
              let i = s.column(at: b.pos.x) else { return false }
        return s.occluded[i]
    }

    /// How high something sits on a surface column: on the crust, half sunk.
    /// The tree's pot stands on a window's bare edge.
    func restHeight(_ kind: BodyKind, _ s: Surface, _ i: Int) -> Float {
        if kind == .tree && !s.isFloor { return s.rect.minY }
        return s.rect.minY - s.cells[i] * 0.5
    }

    // MARK: Picking up and throwing

    public var grabbedID: Int? { bodies.first { $0.grabbed }?.id }

    /// Pick up whatever is under the pointer.
    @discardableResult
    public func grabBody(at p: Vec2) -> Int? {
        guard let id = body(at: p), let k = bodies.firstIndex(where: { $0.id == id }) else { return nil }
        bodies[k].grabbed = true
        bodies[k].grabOffset = p - bodies[k].pos
        bodies[k].support = nil
        return id
    }

    /// Move the held body with the pointer. It swings as you move it.
    public func dragGrabbed(to p: Vec2, dt: Float) {
        guard let k = bodies.firstIndex(where: { $0.grabbed }) else { return }
        let target = p - bodies[k].grabOffset
        let v = (target - bodies[k].pos) * (1 / max(dt, 1.0 / 240))
        bodies[k].vel = bodies[k].vel + (v - bodies[k].vel) * 0.5
        bodies[k].pos = target
        if !bodies[k].isLoneBall {
            let swing = max(-0.5, min(0.5, -bodies[k].vel.x * 0.0006))
            bodies[k].angle += (swing - bodies[k].angle) * min(1, 10 * dt)
            bodies[k].angVel = 0
        }
    }

    /// Let go. It flies off with the pointer's velocity.
    public func releaseGrabbed(velocity: Vec2) {
        guard let k = bodies.firstIndex(where: { $0.grabbed }) else { return }
        var v = velocity
        let sp = v.length
        if sp > 2600 { v = v * (2600 / sp) }
        bodies[k].grabbed = false
        bodies[k].vel = v
        bodies[k].support = nil
        bodies[k].angVel = -v.x * 0.002
    }

    // MARK: Simulation

    func updateBodies(_ dt: Float) {
        manageTree()
        guard !bodies.isEmpty else { return }
        for k in bodies.indices {
            var b = bodies[k]           // work on a copy: stepping reads other world state
            stepBody(&b, dt)
            bodies[k] = b
        }
        resolveContacts()
        bodies.removeAll { b in
            if let o = b.opened, o > 1.4 { return true }
            let lost = b.isAirborne && (b.pos.y > bounds.maxY + 300
                || b.pos.x < bounds.minX - 600 || b.pos.x > bounds.maxX + 600)
            return lost
        }
    }

    private func stepBody(_ b: inout Body, _ dt: Float) {
        b.settle = max(0, b.settle - dt * 3)
        b.noStack = max(0, b.noStack - dt)
        if let o = b.opened { b.opened = o + dt }
        if b.kind == .tree { weatherTree(&b, dt) }
        if b.grabbed { return }

        if let sid = b.support {
            if !rideSupport(&b, sid, dt) { b.support = nil }
        } else {
            fly(&b, dt)
        }
        keepOnScreen(&b)

        // Tall things lean back upright on a damped spring, nudged by the wind.
        if b.kind == .present {
            if b.isResting { b.angle *= max(0, 1 - 10 * dt) } else { b.angle += b.angVel * dt }
        } else if !b.isLoneBall {
            let lean = b.kind == .tree ? wind * 0.0009 : wind * 0.0003
            b.angVel += (-55 * (b.angle - lean) - 3.2 * b.angVel) * dt
            b.angle = max(-0.7, min(0.7, b.angle + b.angVel * dt))
        }
    }

    /// The left and right edges of the screens are walls: things bounce off
    /// them instead of rolling away for good.
    private func keepOnScreen(_ b: inout Body) {
        let lo = bounds.minX + b.halfWidth, hi = bounds.maxX - b.halfWidth
        guard hi > lo else { return }
        if b.pos.x < lo || b.pos.x > hi {
            let x = min(max(b.pos.x, lo), hi)
            b.localX += x - b.pos.x
            b.pos.x = x
            let into = b.pos.x <= lo ? b.vel.x < 0 : b.vel.x > 0
            if into { b.vel.x = -b.vel.x * 0.4 }
        }
    }

    /// Resting on a surface: carried by friction, thrown off by its jolts.
    /// Returns false if it has left the surface.
    private func rideSupport(_ b: inout Body, _ sid: Int, _ dt: Float) -> Bool {
        guard let s = surfaceForAnchor(sid) else { return false }      // closed or minimised
        let vs = s.velocity
        let jolt = vs - b.supportVel
        b.supportVel = vs
        // Velocity relative to the surface. Inertia: when the surface changes
        // speed, the body doesn't, so the change shows up here.
        var rel = b.vel - vs
        rel.y += World.gravity * dt
        if rel.y < -World.liftOff {
            // The surface stopped (or dropped away) under a body moving up with it:
            // it carries on into the air. A window flicked upward is a catapult.
            b.vel = vs + rel
            return false
        }
        rel.y = 0
        // Friction drags the body toward the surface's speed. A lone ball rolls,
        // so it barely slows; a snowman or the tree grips.
        let f = b.friction * World.gravity * dt
        rel.x = abs(rel.x) <= f ? 0 : rel.x - f * (rel.x > 0 ? 1 : -1)
        b.localX += rel.x * dt
        let x = s.rect.minX + b.localX
        guard let i = s.column(at: x) else {
            // Slid or rolled off the end.
            b.pos.x = x
            b.vel = vs + rel
            return false
        }
        b.pos = Vec2(x, restHeight(b.kind, s, i))
        b.vel = vs + rel
        if b.isLoneBall { b.spin += rel.x * dt / max(1, b.balls[0]) }
        if !b.isLoneBall { b.angVel -= jolt.x * 0.0022 }
        if b.kind == .tree && jolt.length > 600 {
            shakeTreeSnow(&b, fraction: min(1, (jolt.length - 600) / 1500), kick: vs)
        }
        return true
    }

    /// In the air: gravity, a little drag, and landing (or bouncing) on what's below.
    private func fly(_ b: inout Body, _ dt: Float) {
        let old = b.pos
        b.vel.y = min(b.vel.y + World.gravity * dt, World.terminalFall)
        b.vel.x *= max(0, 1 - 0.15 * dt)
        b.pos = b.pos + b.vel * dt
        if b.isLoneBall { b.spin += b.vel.x * dt / max(1, b.balls[0]) }

        let kind = b.kind
        guard let below = support(below: b.pos.x, from: old.y, rest: { self.restHeight(kind, $0, $1) }),
              b.pos.y >= below.y else { return }
        let s = below.surface
        let vs = s.velocity
        let impact = b.vel.y - vs.y
        b.pos.y = below.y
        if impact * b.restitution > 110 {
            // Bounce.
            b.vel.y = vs.y - impact * b.restitution
            b.vel.x = vs.x + (b.vel.x - vs.x) * 0.8
            landingPuff(at: b.pos, impact: impact * 0.5, width: b.halfWidth * 2, ignore: s.id)
        } else {
            b.support = s.id
            b.localX = b.pos.x - s.rect.minX
            b.supportVel = vs
            b.vel.y = vs.y
            b.settle = 1
            landingPuff(at: b.pos, impact: impact, width: b.halfWidth * 2, ignore: s.id)
            if b.kind == .present && !b.landedOnce { events.append(.presentLanded(id: b.id)) }
            b.landedOnce = true
        }
        if b.kind == .tree && impact > 300 {
            b.angVel += (rnd() - 0.5) * impact * 0.012
            shakeTreeSnow(&b, fraction: 0.7, kick: Vec2(0, -impact * 0.2))
        }
        // A snowman dropped from a height doesn't survive the landing.
        if b.kind == .stack && b.balls.count >= 2 && impact > World.breakingImpact {
            pendingBreaks.append((b.id, Vec2((rnd() - 0.5) * 200, -impact * 0.25)))
        }
    }

    // MARK: Bodies meeting bodies

    private func resolveContacts() {
        // (Hard landings this step have already queued their breaks.)
        var joined = Set<Int>()
        let n = bodies.count
        guard n > 1 else { flushBreaks(); return }
        for i in 0..<(n - 1) {
            for j in (i + 1)..<n {
                if joined.contains(bodies[i].id) || joined.contains(bodies[j].id) { continue }
                if bodies[i].opened != nil || bodies[j].opened != nil { continue }
                if isHidden(bodies[i]) || isHidden(bodies[j]) { continue }
                // A ball dropping onto a stack goes on top of it.
                if let gone = tryStack(i, j) ?? tryStack(j, i) {
                    joined.insert(gone)
                    continue
                }
                collide(i, j)
            }
        }
        bodies.removeAll { joined.contains($0.id) }
        flushBreaks()
    }

    /// If body `a` is a lone ball falling onto the top of unfinished stack `b`,
    /// put it on top. Returns the id of the ball that was absorbed.
    private func tryStack(_ a: Int, _ b: Int) -> Int? {
        let ball = bodies[a], stack = bodies[b]
        guard ball.isLoneBall, !ball.grabbed, ball.support == nil, ball.noStack <= 0,
              stack.kind == .stack, stack.balls.count < 3, !stack.grabbed, stack.noStack <= 0,
              stack.support != nil,                                  // onto something standing
              ball.vel.y - stack.vel.y > -30 else { return nil }   // coming down onto it
        guard let top = stack.circles().last, let bc = ball.circles().first else { return nil }
        let dx = abs(bc.c.x - top.c.x)
        let dy = top.c.y - bc.c.y                                    // ball above the top ball
        guard dy > 0, dx < top.r * 0.8 + ball.balls[0] * 0.3,
              (bc.c - top.c).length < top.r + ball.balls[0] + 2 else { return nil }
        bodies[b].balls.append(ball.balls[0])
        bodies[b].settle = 1
        if bodies[b].complete { celebrate(bodies[b]) }
        return ball.id
    }

    private func collide(_ i: Int, _ j: Int) {
        let a = bodies[i], b = bodies[j]
        if a.grabbed && b.grabbed { return }
        var best: (n: Vec2, depth: Float)?
        for ca in a.circles() {
            for cb in b.circles() {
                let d = cb.c - ca.c
                let dist = max(0.001, d.length)
                let depth = ca.r + cb.r - dist
                if depth > 0 && (best == nil || depth > best!.depth) {
                    best = (d * (1 / dist), depth)
                }
            }
        }
        guard let hit = best else { return }
        let n = hit.n
        let rv = (b.vel - a.vel).x * n.x + (b.vel - a.vel).y * n.y
        let invA: Float = a.grabbed ? 0 : 1 / a.mass
        let invB: Float = b.grabbed ? 0 : 1 / b.mass
        guard invA + invB > 0 else { return }
        if rv < 0 {
            let speed = -rv
            // Strike: a snowman hit hard enough topples and falls apart. It
            // crumbles rather than pushing back, so whatever hit it barely
            // slows down and can carry on into the next one.
            let breakA = speed > World.strikeSpeed && a.kind == .stack && a.balls.count >= 2 && !a.grabbed
            let breakB = speed > World.strikeSpeed && b.kind == .stack && b.balls.count >= 2 && !b.grabbed
            if breakA || breakB {
                if breakB {
                    pendingBreaks.append((b.id, n * (speed * 0.6)))
                    if !breakA { bodies[i].vel = a.vel * 0.85 }
                }
                if breakA {
                    pendingBreaks.append((a.id, n * (-speed * 0.6)))
                    if !breakB { bodies[j].vel = b.vel * 0.85 }
                }
            } else {
                let e: Float = 0.35
                let jImp = (1 + e) * speed / (invA + invB)
                bodies[i].vel = a.vel - n * (jImp * invA)
                bodies[j].vel = b.vel + n * (jImp * invB)
            }
            // A knock lifts a resting body off its surface if it pushes it upward.
            for k in [i, j] where bodies[k].isResting && bodies[k].vel.y < bodies[k].supportVel.y - 90 {
                bodies[k].support = nil
            }
        }
        // Push apart so they don't overlap. Resting bodies only slide sideways.
        let share = hit.depth / (invA + invB)
        for (k, sign, inv) in [(i, Float(-1), invA), (j, Float(1), invB)] where inv > 0 {
            var push = n * (sign * share * inv)
            if bodies[k].isResting { push.y = 0; bodies[k].localX += push.x }
            bodies[k].pos = bodies[k].pos + push
        }
    }

    /// Snowmen that were struck or landed too hard come apart into balls.
    private func flushBreaks() {
        guard !pendingBreaks.isEmpty else { return }
        let breaks = pendingBreaks
        pendingBreaks.removeAll()
        for (id, kick) in breaks {
            guard let k = bodies.firstIndex(where: { $0.id == id }) else { continue }
            let man = bodies.remove(at: k)
            let wasSnowman = man.complete
            for (n, c) in man.circles().enumerated() {
                let r = man.balls[n]
                let up = Float(n) * 60
                let v = man.vel + kick * (0.6 + 0.3 * Float(n)) + Vec2((rnd() - 0.5) * 120, -120 - up - rnd() * 120)
                let piece = addBody(.stack, at: Vec2(c.c.x, c.c.y + r), vel: v, balls: [r])
                if let p = bodies.firstIndex(where: { $0.id == piece }) { bodies[p].noStack = 2 }
            }
            landingPuff(at: man.pos, impact: 400, width: man.halfWidth * 3, ignore: Int.min)
            events.append(.snowmanToppled(at: man.pos, wasSnowman: wasSnowman))
        }
    }

    /// Hat, scarf and carrot go on; sparkles and a chime.
    func celebrate(_ man: Body) {
        let h = man.height
        events.append(.snowmanBuilt(at: Vec2(man.pos.x, man.pos.y - h)))
        for _ in 0..<24 {
            let a = rnd() * Float.pi * 2
            particles.append(Particle(p: Vec2(man.pos.x, man.pos.y - h * 0.6),
                                      v: Vec2(cos(a), sin(a)) * (40 + rnd() * 70), r: 0.8 + rnd() * 0.6,
                                      phase: rnd() * 6.28, alpha: 1, kind: .sparkle, life: 1 + rnd(),
                                      tint: SIMD3(0.85, 0.93, 1)))
        }
    }

    /// A plough's blade scoops up whatever is resting in its path and lobs it
    /// over the cab, so it lands behind. Nothing is lost.
    func tossBodies(on f: Surface, from lo: Float, to hi: Float, dir: Float, speed: Float) {
        for k in bodies.indices where bodies[k].support == f.id {
            let x = bodies[k].pos.x
            guard x >= lo && x <= hi else { continue }
            bodies[k].support = nil
            bodies[k].vel = Vec2(dir * speed - dir * (150 + rnd() * 60), -560 - rnd() * 120)
            bodies[k].angVel = (rnd() - 0.5) * 4
        }
    }

    // MARK: The tree

    /// Keep exactly one tree in the world when the tree is switched on.
    private func manageTree() {
        let placement = config.treePlacement
        if placement == .off {
            bodies.removeAll { $0.kind == .tree }
            treePlacementShown = .off
            return
        }
        let has = bodies.contains { $0.kind == .tree }
        if placement != treePlacementShown || !has || treeNeedsMove {
            guard !screens.isEmpty, !floors.isEmpty else { return }
            treePlacementShown = placement
            treeNeedsMove = false
            let snow = bodies.first { $0.kind == .tree }?.snow ?? 0
            bodies.removeAll { $0.kind == .tree }
            if placement == .window, let w = windows.first(where: { $0.warm }) ?? windows.first {
                let x = w.rect.minX + w.rect.w * 0.78
                addBody(.tree, at: Vec2(x, w.rect.minY), restingOn: w)
            } else {
                let sc = screens[0].frame
                let x = sc.minX + sc.w * 0.86
                let f = floors.first { x >= $0.rect.minX && x < $0.rect.maxX } ?? floors[0]
                let y = f.column(at: x).map { restHeight(.tree, f, $0) } ?? f.rect.minY
                addBody(.tree, at: Vec2(x, y), restingOn: f)
            }
            if let k = bodies.firstIndex(where: { $0.kind == .tree }) { bodies[k].snow = snow }
        }
    }

    /// Stand the tree on whichever window is in front right now.
    public func moveTreeToFrontWindow() {
        treeNeedsMove = true
    }

    public var tree: Body? { bodies.first { $0.kind == .tree } }

    private func weatherTree(_ b: inout Body, _ dt: Float) {
        let warm = b.support.flatMap { byID[$0]?.warm } ?? false
        if !config.snowing { b.snow -= 0.02 * dt }
        if warm && config.warmWindowsMelt { b.snow -= 0.003 * dt }
        b.snow = max(0, b.snow)
    }

    /// A flake that drifts into the branches may stick.
    func treeCatches(_ p: Particle, from old: Vec2) -> Bool {
        guard p.kind == .flake, let k = bodies.firstIndex(where: { $0.kind == .tree }) else { return false }
        let t = bodies[k]
        guard !isHidden(t) else { return false }
        func inside(_ q: Vec2) -> Bool {
            let h = t.pos.y - q.y
            return h > 12 && h < 108 && abs(q.x - t.pos.x) < TreeShape.halfWidth(atHeight: h)
        }
        guard inside(p.p), !inside(old), rnd() < 0.6 else { return false }
        bodies[k].snow = min(1, t.snow + Float.pi * p.r * p.r * World.flakeDensity / 900)
        return true
    }

    func shakeTreeSnow(_ b: inout Body, fraction: Float, kick: Vec2) {
        let amount = b.snow * fraction
        guard amount > 0.01 else { return }
        b.snow -= amount
        for _ in 0..<Int(amount * 50) {
            let h = 14 + rnd() * 90
            let hw = TreeShape.halfWidth(atHeight: h)
            spawnClump(at: Vec2(b.pos.x + (rnd() * 2 - 1) * hw, b.pos.y - h),
                       v: kick * 0.6 + Vec2((rnd() - 0.5) * 80, -rnd() * 60), volume: 6)
        }
    }

    // MARK: Drawing

    func buildBodyInstances(_ out: inout [Instance], _ t: Float) {
        // The tree at the back, then snowmen and balls, presents in front.
        for pass in [BodyKind.tree, .stack, .present] {
            for b in bodies where b.kind == pass && !isHidden(b) {
                switch b.kind {
                case .tree: drawTree(b, t, &out)
                case .stack: drawStack(b, &out)
                case .present: drawPresent(b, &out)
                }
            }
        }
    }

    private func drawStack(_ b: Body, _ out: inout [Instance]) {
        let snow = SIMD4<Float>(0.97, 0.98, 1, 1)
        let p = Painter(origin: b.pos, angle: b.isLoneBall ? 0 : b.angle)
        let centers = b.ballOffsets()
        let squash = b.settle * 0.12
        for (n, r) in b.balls.enumerated() {
            p.add(&out, Prim.circle, 0, centers[n], r * 2 * (1 + squash), r * 2 * (1 - squash), snow,
                  extra: SIMD2(0, 0.28))
        }
        if b.isLoneBall {
            // Flecks that turn with the ball, so you can see it roll.
            let r = b.balls[0], cy = centers[0]
            for k in 0..<3 {
                let a = b.spin + Float(k) * 2.1
                p.add(&out, Prim.circle, cos(a) * r * 0.55, cy + sin(a) * r * 0.55, r * 0.22, r * 0.22,
                      SIMD4(0.82, 0.86, 0.93, 1))
            }
        }
        if b.complete { decorate(b.balls, centers, p, &out) }
    }
}
