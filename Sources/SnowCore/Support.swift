import Foundation

/// What's underneath: used by every free body (the tree, snowmen, snowballs,
/// presents) to find where it lands.
extension World {
    static let gravity: Float = 1400
    static let terminalFall: Float = 1600

    /// The highest surface at `x` that is at or below `y`: a window whose top
    /// edge is visible there, or the ground. `rest` says how high something
    /// sits on a given surface column (on the crust, half sunk, on the bare edge…).
    func support(below x: Float, from y: Float,
                 rest: (Surface, Int) -> Float) -> (surface: Surface, y: Float)? {
        var best: (surface: Surface, y: Float)?
        for s in surfaces {
            guard let i = s.column(at: x) else { continue }
            // A window's top edge hidden behind another window can't catch anything:
            // the falling thing passes in front of it.
            if !s.isFloor && s.occluded[i] { continue }
            let top = rest(s, i)
            guard top >= y - 0.5 else { continue }          // only surfaces below us
            if best == nil || top < best!.y { best = (s, top) }
        }
        return best
    }

    /// A little burst of powder where something heavy lands.
    func landingPuff(at p: Vec2, impact: Float, width: Float, ignore: Int) {
        let n = min(16, 3 + Int(impact / 70))
        for _ in 0..<n {
            spawnClump(at: Vec2(p.x + (rnd() - 0.5) * width, p.y - 2),
                       v: Vec2((rnd() - 0.5) * 140, -40 - rnd() * min(200, impact * 0.25)),
                       volume: 3, ignore: ignore)
        }
    }
}
