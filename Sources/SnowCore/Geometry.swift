import Foundation

/// 2D vector in screen points. Global coordinates: origin at the top-left of the
/// primary display, y grows downward (same as CoreGraphics window bounds).
public struct Vec2: Equatable {
    public var x: Float
    public var y: Float

    public init(_ x: Float, _ y: Float) { self.x = x; self.y = y }

    public static let zero = Vec2(0, 0)

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Float) -> Vec2 { Vec2(a.x * s, a.y * s) }

    public var length: Float { (x * x + y * y).squareRoot() }
}

public struct Rect: Equatable {
    public var x: Float
    public var y: Float
    public var w: Float
    public var h: Float

    public init(x: Float, y: Float, w: Float, h: Float) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    public static let zero = Rect(x: 0, y: 0, w: 0, h: 0)

    public var minX: Float { x }
    public var maxX: Float { x + w }
    /// Top edge (y grows downward).
    public var minY: Float { y }
    /// Bottom edge.
    public var maxY: Float { y + h }

    public func contains(_ p: Vec2) -> Bool {
        p.x >= minX && p.x < maxX && p.y >= minY && p.y < maxY
    }

    public func union(_ o: Rect) -> Rect {
        if w == 0 && h == 0 { return o }
        let nx = min(minX, o.minX), ny = min(minY, o.minY)
        return Rect(x: nx, y: ny, w: max(maxX, o.maxX) - nx, h: max(maxY, o.maxY) - ny)
    }
}

/// Small, fast, seedable RNG so the physics is deterministic in tests.
public struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
