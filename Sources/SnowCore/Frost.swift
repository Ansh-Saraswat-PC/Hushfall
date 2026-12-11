import Foundation

public enum FrostState: Equatable {
    case off
    /// Ice is creeping in from the edges (or has covered the screen).
    case freezing
    /// Melting away after a double-click or "Thaw".
    case thawing
}

/// A coarse grid of ice thickness (0...1) over one screen, like a frosted
/// windscreen. The shader turns it into crystalline frost; the grid only says
/// where the ice is and how thick.
public final class FrostLayer {
    public let frame: Rect
    public let cell: Float
    public let cols: Int
    public let rows: Int
    /// Ice thickness per cell, row-major from the top-left.
    public internal(set) var ice: [Float]
    /// The same, as bytes, ready to upload to an r8 texture.
    public internal(set) var bytes: [UInt8]
    /// Clock time at which each cell starts to freeze.
    var freezeAt: [Float]
    /// Smooth noise per cell, 0...1: makes the ice front feathery and the thaw patchy.
    let grain: [Float]

    init(frame: Rect, cell: Float = 6, seed: Int) {
        self.frame = frame
        self.cell = cell
        cols = max(1, Int((frame.w / cell).rounded(.up)))
        rows = max(1, Int((frame.h / cell).rounded(.up)))
        let n = cols * rows
        ice = Array(repeating: 0, count: n)
        bytes = Array(repeating: 0, count: n)
        var g = [Float](repeating: 0, count: n)
        var f = [Float](repeating: 0, count: n)
        for r in 0..<rows {
            for c in 0..<cols {
                let x = (Float(c) + 0.5) * cell, y = (Float(r) + 0.5) * cell
                let k = r * cols + c
                let noise = FrostLayer.fbm(x * 0.008, y * 0.008, seed: seed)
                g[k] = noise
                // Frost forms first at the edges and corners of the glass and
                // creeps inward with a ragged, fern-like front.
                let edge = min(min(x, frame.w - x), min(y, frame.h - y))
                // An even sheet creeping in from the edges, with just a gently wavy front.
                f[k] = edge / 75 + noise * 0.9 + World.hash(k, seed) * 0.08
            }
        }
        grain = g
        freezeAt = f
    }

    public func value(at p: Vec2) -> Float {
        let c = Int((p.x - frame.minX) / cell), r = Int((p.y - frame.minY) / cell)
        guard p.x >= frame.minX, p.y >= frame.minY, c < cols, r < rows else { return 0 }
        return ice[r * cols + c]
    }

    public var coverage: Float { ice.reduce(0, +) / Float(ice.count) }

    // Value noise with a few octaves.
    static func fbm(_ x: Float, _ y: Float, seed: Int) -> Float {
        var sum: Float = 0, amp: Float = 0.5, fx = x, fy = y
        for o in 0..<4 {
            sum += amp * valueNoise(fx, fy, seed: seed &+ o &* 17)
            fx *= 2.03; fy *= 2.03; amp *= 0.5
        }
        return sum / 0.9375
    }

    static func valueNoise(_ x: Float, _ y: Float, seed: Int) -> Float {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down))
        let tx = x - Float(xi), ty = y - Float(yi)
        let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
        func h(_ a: Int, _ b: Int) -> Float { World.hash(a &* 7919 &+ b, seed) }
        let a = h(xi, yi), b = h(xi + 1, yi), c = h(xi, yi + 1), d = h(xi + 1, yi + 1)
        return (a + (b - a) * sx) + ((c + (d - c) * sx) - (a + (b - a) * sx)) * sy
    }
}

extension World {
    public var frostActive: Bool { frostState != .off }

    /// Ice creeps across every screen like a frozen windscreen.
    public func freezeScreen() {
        if frostState == .off || frost.count != screens.count { rebuildFrost() }
        frostState = .freezing
    }

    /// Melt the frost smoothly away.
    public func thawScreen() {
        guard frostState != .off else { return }
        frostState = .thawing
    }

    /// Ice thickness under a point (0 where there is no frost).
    public func frost(at p: Vec2) -> Float {
        guard frostState != .off else { return 0 }
        for layer in frost where layer.frame.contains(p) { return layer.value(at: p) }
        return 0
    }

    /// Scrape a clear stroke through the ice, like an ice scraper on glass.
    /// Scraped glass refreezes slowly.
    public func scrapeFrost(from a: Vec2, to b: Vec2, radius: Float) {
        guard frostState == .freezing else { return }
        let d = b - a
        let len = d.length
        let steps = max(1, Int(len / 3))
        var shaved: Float = 0
        for k in 0...steps {
            let p = a + d * (Float(k) / Float(steps))
            for layer in frost where layer.frame.contains(p) {
                shaved += scrape(layer, at: p, radius: radius)
            }
        }
        // A few ice shavings fall from the scraper.
        if shaved > 2 {
            for _ in 0..<min(4, Int(shaved / 2)) {
                particles.append(Particle(p: b + Vec2((rnd() - 0.5) * radius, (rnd() - 0.5) * radius),
                                          v: Vec2((rnd() - 0.5) * 40, 20 + rnd() * 40), r: 0.8 + rnd() * 0.8,
                                          phase: rnd() * 6.28, alpha: 0.85, kind: .flake, life: 4))
            }
        }
    }

    private func scrape(_ layer: FrostLayer, at p: Vec2, radius: Float) -> Float {
        let lx = p.x - layer.frame.minX, ly = p.y - layer.frame.minY
        let c0 = max(0, Int((lx - radius) / layer.cell)), c1 = min(layer.cols - 1, Int((lx + radius) / layer.cell))
        let r0 = max(0, Int((ly - radius) / layer.cell)), r1 = min(layer.rows - 1, Int((ly + radius) / layer.cell))
        guard c0 <= c1, r0 <= r1 else { return 0 }
        var removed: Float = 0
        for r in r0...r1 {
            for c in c0...c1 {
                let cx = (Float(c) + 0.5) * layer.cell - lx, cy = (Float(r) + 0.5) * layer.cell - ly
                let dist = (cx * cx + cy * cy).squareRoot()
                guard dist < radius else { continue }
                let k = r * layer.cols + c
                // Soft-edged blade: clean in the middle, feathered at the rim.
                let keep = max(0, min(1, (dist / radius - 0.55) / 0.45))
                let before = layer.ice[k]
                layer.ice[k] = min(before, before * keep)
                removed += before - layer.ice[k]
                layer.freezeAt[k] = max(layer.freezeAt[k], frostClock + 14 + layer.grain[k] * 8)
            }
        }
        return removed
    }

    func rebuildFrost() {
        frost = screens.enumerated().map { FrostLayer(frame: $0.element.frame, seed: 4001 + $0.offset) }
        frostClock = 0
    }

    func updateFrost(_ dt: Float) {
        guard frostState != .off else { return }
        frostClock += dt
        var anyIce = false
        for layer in frost {
            for k in 0..<layer.ice.count {
                var v = layer.ice[k]
                switch frostState {
                case .freezing:
                    if frostClock > layer.freezeAt[k] && v < 1 {
                        v += (1 - v) * min(1, dt * (0.9 + layer.grain[k]))
                        if v > 0.995 { v = 1 }
                    }
                case .thawing:
                    v = max(0, v - dt * (0.35 + 0.5 * layer.grain[k]))
                case .off:
                    break
                }
                layer.ice[k] = v
                layer.bytes[k] = UInt8(max(0, min(255, v * 255)))
                if v > 0 { anyIce = true }
            }
        }
        if frostState == .thawing && !anyIce {
            frostState = .off
            frost.removeAll()
            events.append(.frostCleared)
        }
    }
}
