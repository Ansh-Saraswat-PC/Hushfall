import Foundation

public struct SnowConfig: Equatable {
    /// Is snow currently falling? When false, existing snow slowly thaws away.
    public var snowing = true
    /// Snowfall multiplier. 1 = steady snow (about 45 flakes/s per 1000 pt of screen width).
    public var intensity: Float = 1
    /// 0 = still air, 1 = gale-force gusts.
    public var windiness: Float = 0.4
    public var accumulateOnWindows = true
    public var accumulateOnFloor = true
    /// The focused (frontmost) window is "warm" and slowly melts its snow, which drips.
    public var warmWindowsMelt = true
    /// The cursor stirs flakes; holding Option rolls snowballs through drifts.
    public var cursorInteraction = true
    /// Deepest a drift on a window may get, in points. A hard cap: anything
    /// above it spills off the window's corners.
    public var maxWindowDepth: Float = 20
    /// Deepest the snowbank along the bottom of the screen / Dock may get, in
    /// points. Only "Bury my desktop" goes deeper.
    public var maxFloorDepth: Float = 24
    /// Fewer flakes, gentler wind, no spindrift.
    public var reducedMotion = false

    // Festive extras
    public var lightsOn = true
    public var lightPattern: LightPattern = .twinkle
    public var lightPalette: LightPalette = .classic
    public var treePlacement: TreePlacement = .window
    /// Send the snowcat out by itself when the ground gets deep.
    public var autoPlough = true
    /// Fairy lights along the tops of windows.
    public var windowLights: WindowLightMode = .off
    public var campfireOn = false
    /// Santa flies over every so often by himself.
    public var santaVisits = true

    public init() {}
}

public enum LightPattern: Int, CaseIterable {
    case steady, twinkle, chase, breathe, party
}

public enum LightPalette: Int, CaseIterable {
    case classic, warmWhite, icy
}

public enum TreePlacement: Int, CaseIterable {
    case off, window, ground
}

public enum WindowLightMode: Int, CaseIterable {
    /// No lights on windows.
    case off
    /// Slow, gentle twinkle.
    case twinkle
    /// Pulse to whatever the Mac is playing; falls back to twinkle without audio.
    case music
}

/// Loudness of the Mac's audio output, fed in by the app each frame.
public struct AudioInput: Equatable {
    /// Audio capture is running (permission granted).
    public var live = false
    /// Smoothed loudness relative to the recent average, 0...1.
    public var level: Float = 0
    /// Increments on every detected beat.
    public var beats = 0

    public init(live: Bool = false, level: Float = 0, beats: Int = 0) {
        self.live = live; self.level = level; self.beats = beats
    }
}

/// Things that happened in the world that the app may want to react to (sounds, popups).
public enum WorldEvent: Equatable {
    case snowmanBuilt(at: Vec2)
    case presentLanded(id: Int)
    case presentOpened(id: Int, at: Vec2)
    case santaArrived
    case frostCleared
    /// A snowman (or a stack of balls) was knocked over or landed too hard.
    case snowmanToppled(at: Vec2, wasSnowman: Bool)
}

public enum ParticleKind: UInt8 {
    /// A falling snowflake. Drifts with the wind, flutters, slow terminal velocity.
    case flake
    /// A clump of settled snow knocked loose. Falls ballistically.
    case clump
    /// A meltwater drop. Hangs on the edge for a moment, then falls fast.
    case drop
    /// Exhaust from the snowplough. Rises, spreads, fades.
    case smoke
    /// A glowing ember from the fire. Rises, flickers out.
    case ember
    /// A twinkle of magic: Santa's trail, a present opening. Drifts down and fades.
    case sparkle
}

public struct Particle {
    public var p: Vec2
    public var v: Vec2
    public var r: Float
    /// Flutter phase for flakes; hang timer for drops.
    public var phase: Float
    public var alpha: Float
    public var kind: ParticleKind
    public var life: Float
    /// Surface id this particle passes through (snow knocked off a window
    /// should not land straight back on it).
    public var ignoreID: Int = Int.min
    /// Tint for sparkles and embers.
    public var tint = SIMD3<Float>(1, 1, 1)
}

/// A window as reported by the OS. Rect in global top-left-origin points.
public struct TrackedWindow: Equatable {
    public var id: Int
    public var rect: Rect
    public var focused: Bool

    public init(id: Int, rect: Rect, focused: Bool = false) {
        self.id = id; self.rect = rect; self.focused = focused
    }
}

public struct ScreenInfo: Equatable {
    /// Full screen frame, global top-left-origin points.
    public var frame: Rect
    /// Where the ground is: the top of the Dock, or the bottom of the screen.
    public var floorY: Float
    /// Just below the menu bar: where the string lights hang from.
    public var topY: Float

    public init(frame: Rect, floorY: Float, topY: Float? = nil) {
        self.frame = frame; self.floorY = floorY
        self.topY = topY ?? frame.minY + 24
    }
}

public struct InputState {
    public var cursor: Vec2?
    public var cursorVelocity: Vec2
    /// ⌥ Option is held: roll a snowball through the drift under the cursor.
    public var rolling: Bool

    public init(cursor: Vec2? = nil, cursorVelocity: Vec2 = .zero, rolling: Bool = false) {
        self.cursor = cursor; self.cursorVelocity = cursorVelocity; self.rolling = rolling
    }
}

/// One GPU instance. Layout matches `Instance` in the Metal shader (48 bytes).
public struct Instance {
    public var center: SIMD2<Float>
    public var size: SIMD2<Float>
    public var color: SIMD4<Float>
    /// See `Prim`.
    public var kind: Float
    public var rot: Float
    /// Per-kind parameters, see `Prim`.
    public var extra: SIMD2<Float>

    public init(center: SIMD2<Float>, size: SIMD2<Float>, color: SIMD4<Float>,
                kind: Float, rot: Float = 0, extra: SIMD2<Float> = .zero) {
        self.center = center; self.size = size; self.color = color
        self.kind = kind; self.rot = rot; self.extra = extra
    }
}

/// Shape kinds understood by the fragment shader. All sizes are in points.
public enum Prim {
    /// Soft round flake. color.a = opacity.
    public static let flake: Float = 0
    /// Drift column. extra.x = column height.
    public static let drift: Float = 1
    public static let drop: Float = 2
    public static let clump: Float = 3
    /// Solid rounded rectangle. extra.x = corner radius, extra.y = top-to-bottom shading.
    public static let rect: Float = 4
    /// Solid circle, or ellipse when width and height differ. extra.y = gloss.
    public static let circle: Float = 5
    /// Additive light glow (adds light, never darkens).
    public static let glow: Float = 6
    /// Tree tier: a triangle pointing up. extra.y = snow cover 0...1.
    public static let tier: Float = 7
    /// Glass light bulb. extra.x = brightness 0...1.
    public static let bulb: Float = 8
    /// Five-point star. extra.x = brightness.
    public static let star: Float = 9
    /// Plain triangle pointing up (rotate it to point elsewhere).
    public static let triangle: Float = 10
    /// Flame tongue: round base, flickering tip, white-hot core. Emissive.
    public static let flame: Float = 11
    /// Trapezoid. size.x = bottom width, extra.x = top width as a fraction of
    /// the bottom, extra.y = sideways shift of the top edge in points.
    public static let trap: Float = 12
}

/// Builds instances in a local frame (x right, y down, origin at an anchor),
/// optionally mirrored, scaled and rotated about the anchor.
public struct Painter {
    public var origin: Vec2
    public var mirror: Float      // +1 normal, -1 flipped horizontally
    public var angle: Float       // radians, about the origin
    public var scale: Float
    private let c: Float
    private let s: Float

    public init(origin: Vec2, mirror: Float = 1, angle: Float = 0, scale: Float = 1) {
        self.origin = origin; self.mirror = mirror; self.angle = angle; self.scale = scale
        c = cos(angle); s = sin(angle)
    }

    public func point(_ x: Float, _ y: Float) -> SIMD2<Float> {
        let lx = x * mirror * scale, ly = y * scale
        return SIMD2(origin.x + lx * c - ly * s, origin.y + lx * s + ly * c)
    }

    public func add(_ out: inout [Instance], _ kind: Float, _ x: Float, _ y: Float, _ w: Float, _ h: Float,
                    _ color: SIMD4<Float>, rot: Float = 0, extra: SIMD2<Float> = .zero) {
        var e = extra
        if kind == Prim.rect { e.x *= scale }                 // corner radius is a length
        if kind == Prim.trap { e.y *= scale * mirror }        // the slant flips with the drawing
        out.append(Instance(center: point(x, y), size: SIMD2(w * scale, h * scale), color: color,
                            kind: kind, rot: rot * mirror + angle, extra: e))
    }
}
