import Foundation

/// A snowball being rolled through a drift with ⌥ Option held. Let go and it
/// becomes a free body: a ball you can roll, throw, stack or bowl with.
public struct Snowball {
    public let surfaceID: Int
    /// Position along the surface, from its left edge.
    public internal(set) var localX: Float
    public internal(set) var r: Float
    var volume: Float
    var spin: Float = 0
    /// Centre of the ball in global points, kept current while it rolls.
    public internal(set) var center = Vec2.zero
}

extension World {
    static let maxBall: Float = 28
    static let minBall: Float = 4
    /// Let go of a rolled ball within this many times the two radii of an
    /// unfinished stack on the same surface, and it is lifted on top.
    static let stackReach: Float = 1.5

    func updateRolling(_ input: InputState, _ dt: Float) {
        guard config.cursorInteraction, input.rolling, let c = input.cursor, grabbedID == nil else {
            if let ball = rollingBall { placeSnowball(ball) }
            rollingBall = nil
            return
        }

        if rollingBall == nil {
            // Start a ball wherever the cursor touches a drift; even a thin
            // layer is enough to get going.
            for s in surfaces {
                guard let i = s.column(at: c.x), !s.occluded[i], s.cells[i] >= 0.5 else { continue }
                let top = s.rect.minY - s.cells[i]
                guard c.y >= top - 22, c.y <= s.rect.minY + 8 else { continue }
                let local = c.x - s.rect.minX
                take(from: s, around: local, halfWidth: 4, amount: 3)
                var ball = Snowball(surfaceID: s.id, localX: local, r: World.minBall,
                                    volume: Float.pi * World.minBall * World.minBall)
                ball.center = ballCenter(ball, on: s)
                rollingBall = ball
                break
            }
            return
        }

        guard var ball = rollingBall else { return }
        guard let s = surfaceForAnchor(ball.surfaceID), ball.localX >= 0, ball.localX <= s.rect.w else {
            // The window under it closed or shrank away: the ball drops.
            dropLoose(ball)
            rollingBall = nil
            return
        }
        // Follow the cursor along the surface, at a rolling pace.
        let target = min(max(c.x - s.rect.minX, ball.r), max(ball.r, s.rect.w - ball.r))
        let step = max(-600 * dt, min(600 * dt, target - ball.localX))
        ball.localX += step
        ball.spin += step / ball.r
        // Pick up snow from under the ball as it rolls: bigger balls gather more.
        if abs(step) > 0.01 && ball.r < World.maxBall {
            let gathered = take(from: s, around: ball.localX, halfWidth: ball.r * 0.6, amount: abs(step) * 0.25)
            ball.volume += gathered
            ball.r = min(World.maxBall, (ball.volume / Float.pi).squareRoot())
        }
        ball.center = ballCenter(ball, on: s)
        rollingBall = ball
    }

    private func ballCenter(_ ball: Snowball, on s: Surface) -> Vec2 {
        let x = s.rect.minX + ball.localX
        let snowH = s.column(at: x).map { s.cells[$0] } ?? 0
        return Vec2(x, s.rect.minY - snowH - ball.r * 0.9)
    }

    /// A ball that has lost its footing falls as a free body.
    private func dropLoose(_ ball: Snowball) {
        addBody(.stack, at: Vec2(ball.center.x, ball.center.y + ball.r * 0.9), balls: [ball.r])
    }

    /// Remove up to `amount` points of depth from each column under a span; returns area taken.
    @discardableResult
    private func take(from s: Surface, around localX: Float, halfWidth: Float, amount: Float) -> Float {
        let i0 = max(0, Int(max(0, localX - halfWidth) / cellW))
        let i1 = min(s.cells.count - 1, Int(max(0, localX + halfWidth) / cellW))
        guard i0 <= i1 else { return 0 }
        var got: Float = 0
        for i in i0...i1 {
            let a = min(s.cells[i], amount)
            s.cells[i] -= a
            got += a * cellW
        }
        return got
    }

    /// Let go of the ball: next to an unfinished stack, it is lifted on top;
    /// otherwise it becomes a snowball resting where it is.
    func placeSnowball(_ ball: Snowball) {
        guard let s = surfaceForAnchor(ball.surfaceID), ball.localX >= 0, ball.localX <= s.rect.w else {
            dropLoose(ball)
            return
        }
        let x = s.rect.minX + ball.localX
        var best: (k: Int, d: Float)?
        for (k, b) in bodies.enumerated() where b.kind == .stack && b.support == s.id && b.balls.count < 3 {
            let d = abs(b.pos.x - x)
            guard d < (b.balls[0] + ball.r) * World.stackReach else { continue }
            if best == nil || d < best!.d { best = (k, d) }
        }
        if let k = best?.k {
            bodies[k].balls.append(ball.r)
            bodies[k].settle = 1
            if bodies[k].complete { celebrate(bodies[k]) }
            return
        }
        let i = s.column(at: x) ?? 0
        addBody(.stack, at: Vec2(x, restHeight(.stack, s, i)), balls: [ball.r], restingOn: s)
    }

    // MARK: Drawing

    func buildRollingBallInstances(_ out: inout [Instance]) {
        guard let ball = rollingBall else { return }
        let snow = SIMD4<Float>(0.97, 0.98, 1, 1)
        let c = ball.center
        out.append(Instance(center: SIMD2(c.x, c.y), size: SIMD2(ball.r * 2, ball.r * 2),
                            color: snow, kind: Prim.circle, extra: SIMD2(0, 0.28)))
        for k in 0..<3 {
            let a = ball.spin + Float(k) * 2.1
            out.append(Instance(center: SIMD2(c.x + cos(a) * ball.r * 0.55, c.y + sin(a) * ball.r * 0.55),
                                size: SIMD2(ball.r * 0.22, ball.r * 0.22),
                                color: SIMD4(0.82, 0.86, 0.93, 1), kind: Prim.circle))
        }
    }

    /// Coal eyes, carrot nose, scarf, stick arms and a top hat, in the
    /// snowman's own frame (it leans and tumbles with them).
    func decorate(_ balls: [Float], _ centers: [Float], _ p: Painter, _ out: inout [Instance]) {
        let rt = balls[2], rm = balls[1]
        let ht = centers[2], mid = centers[1]
        let coal = SIMD4<Float>(0.08, 0.08, 0.09, 1)
        let wood = SIMD4<Float>(0.42, 0.27, 0.15, 1)
        let red = SIMD4<Float>(0.82, 0.13, 0.15, 1)

        for side in [Float(-1), 1] {                                         // stick arms
            p.add(&out, Prim.rect, side * rm * 1.35, mid - rm * 0.25, rm * 1.2, max(1.6, rm * 0.09), wood,
                  rot: side * -0.45, extra: SIMD2(0.8, 0))
            p.add(&out, Prim.rect, side * rm * 1.7, mid - rm * 0.55, rm * 0.4, max(1.3, rm * 0.07), wood,
                  rot: side * -1.1, extra: SIMD2(0.6, 0))
        }
        for k in [Float(-0.35), 0.1] {                                       // buttons
            p.add(&out, Prim.circle, 0, mid + k * rm, rm * 0.16, rm * 0.16, coal)
        }
        let neck = ht + rt * 0.82                                            // scarf
        p.add(&out, Prim.rect, 0, neck, rt * 1.9, rt * 0.36, red, extra: SIMD2(rt * 0.18, 0.3))
        p.add(&out, Prim.rect, rt * 0.45, neck + rt * 0.55, rt * 0.34, rt * 0.95, red,
              rot: -0.18, extra: SIMD2(rt * 0.1, 0.3))
        for side in [Float(-1), 1] {                                         // eyes
            p.add(&out, Prim.circle, side * rt * 0.33, ht - rt * 0.22, rt * 0.17, rt * 0.17, coal)
        }
        p.add(&out, Prim.triangle, rt * 0.42, ht + rt * 0.02, rt * 0.24, rt * 0.75,    // carrot
              SIMD4(0.98, 0.50, 0.12, 1), rot: Float.pi / 2)
        for k in 0..<5 {                                                     // smile
            let a = Float.pi * (0.25 + 0.125 * Float(k))
            p.add(&out, Prim.circle, cos(a) * rt * 0.5, ht + sin(a) * rt * 0.45, rt * 0.09, rt * 0.09, coal)
        }
        let brim = ht - rt * 0.8                                             // top hat
        p.add(&out, Prim.rect, 0, brim, rt * 1.8, rt * 0.2, SIMD4(0.1, 0.1, 0.12, 1), extra: SIMD2(rt * 0.08, 0))
        p.add(&out, Prim.rect, 0, brim - rt * 0.62, rt * 1.1, rt * 1.2, SIMD4(0.12, 0.12, 0.14, 1),
              extra: SIMD2(rt * 0.08, 0.3))
        p.add(&out, Prim.rect, 0, brim - rt * 0.2, rt * 1.1, rt * 0.2, red)
    }
}
