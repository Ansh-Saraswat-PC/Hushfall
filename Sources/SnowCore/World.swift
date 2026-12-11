import Foundation

/// The whole snow simulation. Call `setScreens`, then each frame
/// `updateWindows` (can be at a lower rate), `step`, and `buildInstances`.
public final class World {
    public var config: SnowConfig
    public var maxParticles = 4000

    public internal(set) var particles: [Particle] = []
    /// Windows front-to-back, then the floors.
    public internal(set) var surfaces: [Surface] = []
    public internal(set) var screens: [ScreenInfo] = []
    public internal(set) var wind: Float = 0

    let cellW: Float = 2
    var rng: SplitMix64

    var windows: [Surface] = []
    var floors: [Surface] = []
    var byID: [Int: Surface] = [:]
    var stash: [Int: (cells: [Float], width: Float, time: Double)] = [:]
    var spawnCarry: [Float] = []
    var windTarget: Float = 0
    var windTimer: Float = 0
    var windBias: Float = 1
    var bounds = Rect.zero
    public internal(set) var time: Double = 0

    // Festive extras (see Plough.swift, Decorations.swift).
    public internal(set) var ploughs: [Plough] = []
    var buryTime: Float = 0
    var buried = false
    var autoPloughCheck: Float = 2
    var lastAutoPlough: Double = -1e9
    public internal(set) var frost: [FrostLayer] = []
    public internal(set) var frostState: FrostState = .off
    var frostClock: Float = 0
    public internal(set) var santa: Santa?
    var nextSantaVisit: Double = 60 * 25
    /// The tree, snowmen, snowballs and presents.
    public internal(set) var bodies: [Body] = []
    var nextBodyID = 1
    var pendingBreaks: [(Int, Vec2)] = []
    var treePlacementShown: TreePlacement = .off
    var treeNeedsMove = false
    public internal(set) var campfire: Campfire?
    public internal(set) var rollingBall: Snowball?
    /// Fed by the app each frame when the light show listens to music.
    public var audio = AudioInput()
    var lastBeats = 0
    var beatPulse: Float = 0
    var lastAudioSound: Double = -100
    public internal(set) var events: [WorldEvent] = []

    // Tunables. Units are points and seconds.
    static let flakeDensity: Float = 0.35     // how much a flake compacts when it lands
    static let shedAccelStart: Float = 9000   // window acceleration where snow starts to come loose
    static let shedAccelRange: Float = 30000
    static let warmMeltRate: Float = 0.05     // pt/s on the focused window
    static let thawRate: Float = 0.35         // pt/s when snowfall is turned off
    static let dropVolume: Float = 14
    static let reposeSlope: Float = 0.75      // max height step between neighbouring columns, per pt
    static let particleHeadroom = 1500        // extra room for clumps/drops beyond maxParticles

    public init(config: SnowConfig = SnowConfig(), seed: UInt64 = 0x5EED_F1A4E) {
        self.config = config
        self.rng = SplitMix64(seed: seed)
    }

    // MARK: - Public API

    /// Nothing moving, nothing settled, nothing lit: safe to stop drawing.
    public var isIdle: Bool {
        particles.isEmpty && ploughs.isEmpty && buryTime <= 0
            && !config.lightsOn && config.treePlacement == .off
            && config.windowLights == .off && !config.campfireOn
            && frostState == .off && santa == nil
            && bodies.isEmpty && rollingBall == nil
            && surfaces.allSatisfy { s in s.cells.allSatisfy { $0 < 0.2 } }
    }

    /// Hand pending events to the app and clear the queue.
    public func drainEvents() -> [WorldEvent] {
        defer { events.removeAll() }
        return events
    }

    public func setScreens(_ list: [ScreenInfo]) {
        var newFloors: [Surface] = []
        for (i, s) in list.enumerated() {
            let id = -(i + 1)
            let rect = Rect(x: s.frame.x, y: s.floorY, w: s.frame.w, h: max(1, s.frame.maxY - s.floorY))
            if let old = floors.first(where: { $0.id == id }) {
                old.resample(width: rect.w)
                old.rect = rect
                newFloors.append(old)
            } else {
                newFloors.append(Surface(id: id, rect: rect, isFloor: true, cellW: cellW))
            }
        }
        floors = newFloors
        screens = list
        if frostState != .off { rebuildFrost() }
        spawnCarry = Array(repeating: 0, count: list.count)
        bounds = list.reduce(Rect.zero) { $0.union($1.frame) }
        rebuildOrder()
    }

    /// Feed the current on-screen windows, front-to-back. `dt` is the time
    /// since the previous call, used to measure how violently windows move.
    public func updateWindows(_ list: [TrackedWindow], dt: Float) {
        let dt = max(dt, 1.0 / 240)
        var next: [Surface] = []
        var seen = Set<Int>()
        next.reserveCapacity(list.count)

        for w in list where !seen.contains(w.id) {
            seen.insert(w.id)
            let s: Surface
            if let existing = byID[w.id] {
                s = existing
                // Window positions arrive unevenly during a drag (a skipped
                // update then a double step), so smooth velocity before
                // differentiating, or steady drags would look like jerks.
                let raw = Vec2(w.rect.x - s.rect.x, w.rect.y - s.rect.y) * (1 / dt)
                let vel = s.velocity + (raw - s.velocity) * 0.5
                let accel = (vel - s.velocity).length / dt
                if abs(w.rect.w - s.rect.w) > 0.5 { s.resample(width: w.rect.w) }
                s.rect = w.rect
                // A jerk or a shake knocks snow loose. It flies with the
                // window's previous velocity: inertia.
                let frac = min(1, max(0, (accel - World.shedAccelStart) / World.shedAccelRange))
                if frac > 0 { shed(s, fraction: frac, velocity: s.velocity) }
                s.velocity = vel
            } else if let st = stash.removeValue(forKey: w.id), abs(st.width - w.rect.w) < 1 {
                s = Surface(id: w.id, rect: w.rect, isFloor: false, cellW: cellW, cells: st.cells)
            } else {
                s = Surface(id: w.id, rect: w.rect, isFloor: false, cellW: cellW)
            }
            s.warm = w.focused
            next.append(s)
        }

        // Windows that went away. One or two closing: their snow tumbles down.
        // Many vanishing at once is a Space switch or Mission Control: keep it.
        let gone = windows.filter { !seen.contains($0.id) }
        if !gone.isEmpty {
            let bulk = gone.count > 2 || list.isEmpty
            for s in gone {
                if bulk || s.volume < 1 {
                    if s.volume >= 1 { stash[s.id] = (s.cells, s.rect.w, time) }
                } else {
                    shed(s, fraction: 1, velocity: .zero, passThrough: false)
                }
            }
        }
        stash = stash.filter { time - $0.value.time < 600 }

        windows = next
        byID = Dictionary(uniqueKeysWithValues: next.map { ($0.id, $0) })
        rebuildOrder()
    }

    public func step(dt rawDt: Float, input: InputState = InputState()) {
        let dt = min(max(rawDt, 0), 1.0 / 20)
        guard dt > 0 else { return }
        time += Double(dt)
        updateWind(dt)
        if config.snowing || buryTime > 0 { spawn(dt) }
        updateRolling(input, dt)
        updateAudio(dt)
        updateCampfire(dt)
        updateSanta(dt)
        updateBodies(dt)
        integrate(dt, input)
        updatePloughs(dt)
        updateFrost(dt)
        for s in surfaces { settle(s, dt) }
    }

    /// Knock all snow off every window at once.
    public func shakeOffAllWindows() {
        for s in windows { shed(s, fraction: 1, velocity: Vec2(0, -60)) }
    }

    /// Melt away the drift along the bottom of the screens.
    public func clearFloor() {
        for f in floors { f.clearing = true }
    }

    // MARK: - Rendering

    public func buildInstances(into out: inout [Instance]) {
        out.removeAll(keepingCapacity: true)
        let t = Float(time.truncatingRemainder(dividingBy: 3600))

        for s in surfaces {
            // A buried desktop also covers the Dock below the ground line.
            let below: Float = s.isFloor && s.cover.contains(where: { $0 > 0 }) ? s.rect.h : 0
            for i in 0..<s.cells.count {
                let h = s.cells[i]
                let under = below > 0 ? below * s.cover[i] : 0
                guard h + under > 0.2, !s.occluded[i] else { continue }
                let x = s.columnX(i)
                let top = s.rect.minY - h
                let total = h + under
                out.append(Instance(center: SIMD2(x, top + total * 0.5),
                                    size: SIMD2(cellW + 0.8, total),
                                    color: SIMD4(1, 1, 1, 0.98),
                                    kind: Prim.drift, extra: SIMD2(total, 0)))
                // Occasional glint on the snow crust.
                if h > 3 {
                    let hv = World.hash(i, s.id)
                    if hv > 0.985 {
                        let tw = sin(t * 1.7 + hv * 900)
                        if tw > 0.75 {
                            let a = (tw - 0.75) * 4
                            out.append(Instance(center: SIMD2(x, top + 1.2), size: SIMD2(4, 4),
                                                color: SIMD4(1, 1, 1, a), kind: 0))
                        }
                    }
                }
            }
        }

        buildWindowLightInstances(&out, t)
        buildCampfireInstances(&out, t)
        buildBodyInstances(&out, t)
        buildRollingBallInstances(&out)
        buildLightInstances(&out, t)
        buildPloughInstances(&out)
        buildSantaInstances(&out, t)

        for p in particles {
            switch p.kind {
            case .smoke:
                let d = p.r * 2 * 1.8
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(d, d),
                                    color: SIMD4(p.tint.x, p.tint.y, p.tint.z, p.alpha), kind: Prim.flake))
            case .ember, .sparkle:
                let c = p.tint
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(p.r * 10, p.r * 10),
                                    color: SIMD4(c.x, c.y, c.z, p.alpha), kind: Prim.glow))
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(p.r * 2.4, p.r * 2.4),
                                    color: SIMD4(min(1, c.x + 0.3), min(1, c.y + 0.3), min(1, c.z + 0.3), p.alpha),
                                    kind: Prim.flake))
            case .flake:
                let d = p.r * 2 * 1.7
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(d, d),
                                    color: SIMD4(1, 1, 1, p.alpha), kind: 0))
            case .clump:
                let d = p.r * 2.3
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(d, d),
                                    color: SIMD4(0.97, 0.98, 1, p.alpha), kind: 3))
            case .drop:
                let hanging = p.phase > 0
                let len: Float = hanging ? 1.9 : 3.6
                out.append(Instance(center: SIMD2(p.p.x, p.p.y), size: SIMD2(p.r * 1.7, p.r * len),
                                    color: SIMD4(0.80, 0.90, 1.0, p.alpha), kind: 2))
            }
        }
    }

    // MARK: - Internals

    func rnd() -> Float { Float.random(in: 0..<1, using: &rng) }

    static func hash(_ i: Int, _ id: Int) -> Float {
        var h = UInt64(bitPattern: Int64(i &* 73_856_093 ^ id &* 19_349_663))
        h = (h ^ (h >> 33)) &* 0xFF51_AFD7_ED55_8CCD
        h = h ^ (h >> 33)
        return Float(h % 100_000) / 100_000
    }

    func rebuildOrder() {
        surfaces = windows + floors
        computeOcclusion()
    }

    /// A column is hidden if the point just above its window's top edge lies
    /// inside a window that is further forward.
    func computeOcclusion() {
        for (k, s) in surfaces.enumerated() {
            if s.occluded.count != s.cells.count {
                s.occluded = Array(repeating: false, count: s.cells.count)
            }
            if s.isFloor {
                // The snowbank along the bottom is a band in front of everything
                // (like snow piled on the Dock), so it is never hidden. Hiding it
                // behind windows left cliffs along their side edges.
                for i in 0..<s.occluded.count { s.occluded[i] = false }
                continue
            }
            let y = s.rect.minY - 1
            let front = surfaces[0..<k].filter {
                !$0.isFloor && $0.rect.minX < s.rect.maxX && $0.rect.maxX > s.rect.minX
                    && $0.rect.minY <= y && $0.rect.maxY > y
            }
            if front.isEmpty {
                for i in 0..<s.occluded.count { s.occluded[i] = false }
                continue
            }
            for i in 0..<s.cells.count {
                let x = s.columnX(i)
                s.occluded[i] = front.contains { x >= $0.rect.minX && x < $0.rect.maxX }
            }
        }
    }

    func updateWind(_ dt: Float) {
        windTimer -= dt
        if windTimer <= 0 {
            windTimer = 2 + rnd() * 5
            if rnd() < 0.08 { windBias = -windBias }
            let w = config.windiness
            let gust = rnd() * rnd() * 170 * w
            let sign: Float = rnd() < 0.8 ? windBias : -windBias
            windTarget = windBias * 20 * w + sign * gust
            if config.reducedMotion { windTarget *= 0.3 }
        }
        wind += (windTarget - wind) * min(1, dt * 0.7)
    }

    func spawn(_ dt: Float) {
        var rate: Float = 45 * (config.snowing ? config.intensity : 0)
        if buryTime > 0 { rate = max(rate, 45) * 5 }   // a blizzard while the desktop is buried
        if config.reducedMotion { rate *= 0.4 }
        // Flakes blow in from upwind, so seed a margin off that side.
        let margin = min(abs(wind) * 10, 1500)
        for (i, sc) in screens.enumerated() {
            spawnCarry[i] += rate * (sc.frame.w + margin) / 1000 * dt
            while spawnCarry[i] >= 1 {
                spawnCarry[i] -= 1
                guard particles.count < maxParticles else { continue }
                let u = rnd()
                let r = 0.8 + 2.4 * u * u * u   // mostly small flakes, a few big ones
                let x0 = wind > 0 ? sc.frame.minX - margin : sc.frame.minX
                let x = x0 + rnd() * (sc.frame.w + margin)
                let y = sc.frame.minY - 6 - rnd() * 30
                particles.append(Particle(
                    p: Vec2(x, y), v: Vec2(wind, 26 + 22 * r), r: r,
                    phase: rnd() * 6.2832,
                    alpha: min(1, 0.45 + 0.45 * (r - 0.8) / 2.4 + rnd() * 0.1),
                    kind: .flake, life: 120))
            }
        }
    }

    func integrate(_ dt: Float, _ input: InputState) {
        let t = Float(time.truncatingRemainder(dividingBy: 3600))
        let cursor = config.cursorInteraction ? input.cursor : nil
        let cv = input.cursorVelocity
        let cspeed = cv.length
        let reach: Float = 90
        let killMargin: Float = 1800

        var w = 0
        let n = particles.count
        for idx in 0..<n {
            var p = particles[idx]
            let old = p.p

            switch p.kind {
            case .flake:
                // Terminal velocity grows with size; small flakes ride the wind more.
                let fall = 26 + 22 * p.r
                let sway = sin(t * (0.9 + p.r * 0.2) + p.phase) * (10 + 4 * p.r)
                let resp = 1.3 - 0.15 * p.r
                let target = Vec2(wind * resp + sway, fall)
                p.v = p.v + (target - p.v) * min(1, 2.2 * dt)
            case .clump:
                p.v.y = min(p.v.y + 980 * dt, 760)
                p.v.x += (wind * 0.25 - p.v.x) * min(1, 0.8 * dt)
            case .ember:
                p.v.y = max(p.v.y - 20 * dt, -140)
                p.v.x += (wind * 0.35 + sin(t * 5 + p.phase) * 25 - p.v.x) * min(1, 2 * dt)
                p.alpha = max(0, min(1, p.life * 0.6) * (0.75 + 0.25 * sin(t * 23 + p.phase)))
            case .sparkle:
                p.v.y = min(p.v.y + 60 * dt, 60)
                p.v.x *= max(0, 1 - 1.5 * dt)
                p.alpha = max(0, min(1, p.life * 0.8) * (0.6 + 0.4 * sin(t * 17 + p.phase)))
            case .smoke:
                p.v.y = max(p.v.y - 12 * dt, -60)
                p.v.x += (wind * 0.4 - p.v.x) * min(1, dt)
                p.r += 7 * dt
                p.alpha = max(0, p.alpha - 0.18 * dt)
            case .drop:
                if p.phase > 0 {
                    p.phase -= dt            // bead swelling on the edge
                    p.v = .zero
                } else {
                    p.v.y = min(p.v.y + 1300 * dt, 950)
                    p.v.x *= max(0, 1 - 3 * dt)
                }
            }

            if let c = cursor, p.kind != .drop {
                let d = p.p - c
                let dist = d.length
                if dist < reach {
                    let f = 1 - dist / reach
                    // Entrain in the cursor's wake, and get pushed aside by fast moves.
                    p.v = p.v + (cv - p.v) * min(1, f * f * 7 * dt)
                    if cspeed > 40 && dist > 0.001 {
                        p.v = p.v + d * (f * min(cspeed, 1600) * 2.2 * dt / dist)
                    }
                    let sp = p.v.length
                    if sp > 1400 { p.v = p.v * (1400 / sp) }
                }
            }

            p.p = p.p + p.v * dt
            p.life -= dt

            var alive = p.life > 0
                && p.p.y < bounds.maxY + 30
                && p.p.y > bounds.minY - 600
                && p.p.x > bounds.minX - killMargin
                && p.p.x < bounds.maxX + killMargin
            if alive && p.kind == .flake && fireMelts(p) { alive = false }
            let lands = p.kind == .flake || p.kind == .clump || p.kind == .drop
            if alive && lands && p.v.y > 0 && collide(p, from: old) { alive = false }
            if alive {
                particles[w] = p
                w += 1
            }
        }
        // Anything appended during the loop (none today) stays after index n.
        particles.removeSubrange(w..<n)
    }

    /// Did this particle cross the snow line of a surface this step? If so, it settles.
    func collide(_ p: Particle, from old: Vec2) -> Bool {
        if treeCatches(p, from: old) { return true }
        for s in surfaces {
            if s.id == p.ignoreID { continue }
            let accumulates = s.isFloor ? config.accumulateOnFloor : config.accumulateOnWindows
            guard accumulates, let i = s.column(at: p.p.x), !s.occluded[i] else { continue }
            let line = s.rect.minY - s.cells[i]
            guard old.y < line && p.p.y >= line else { continue }
            if p.kind != .drop {
                let density: Float = p.kind == .flake ? World.flakeDensity : 1
                deposit(Float.pi * p.r * p.r * density, on: s, column: i)
            }
            return true
        }
        return false
    }

    func deposit(_ volume: Float, on s: Surface, column i: Int) {
        let dh = volume / cellW
        let cap = s.isFloor ? config.maxFloorDepth : config.maxWindowDepth
        let n = s.cells.count
        let shares: [(Int, Float)] = [(i, 0.5), (i - 1, 0.25), (i + 1, 0.25)]
        for (j, share) in shares {
            let k = min(max(j, 0), n - 1)
            if s.cells[k] < cap { s.cells[k] = min(cap, s.cells[k] + dh * share) }
        }
    }

    /// Turn a fraction of a surface's snow into falling clumps.
    func shed(_ s: Surface, fraction: Float, velocity: Vec2, passThrough: Bool = true) {
        let total = s.volume * fraction
        guard total >= 1 else {
            for i in 0..<s.cells.count { s.cells[i] *= (1 - fraction) }
            return
        }
        let room = max(60, maxParticles + World.particleHeadroom - particles.count)
        let clumpVol = max(5, total / Float(min(room, 900)))
        var carry: Float = 0
        for i in 0..<s.cells.count {
            let amt = s.cells[i] * fraction
            guard amt > 0 else { continue }
            let topY = s.rect.minY - s.cells[i]
            s.cells[i] -= amt
            carry += amt * cellW
            while carry >= clumpVol {
                carry -= clumpVol
                let x = s.rect.minX + (Float(i) + rnd()) * cellW
                let y = topY + rnd() * amt
                let v = velocity * 0.85 + Vec2((rnd() - 0.5) * 60, -rnd() * 40)
                spawnClump(at: Vec2(x, y), v: v, volume: clumpVol, ignore: passThrough ? s.id : Int.min)
            }
        }
    }

    func spawnClump(at p: Vec2, v: Vec2, volume: Float, ignore: Int = Int.min) {
        guard particles.count < maxParticles + World.particleHeadroom else { return }
        let r = min(6, max(1, (volume / Float.pi).squareRoot()))
        particles.append(Particle(p: p, v: v, r: r, phase: 0, alpha: 0.95,
                                  kind: .clump, life: 30, ignoreID: ignore))
    }

    func spawnDrop(on s: Surface) {
        guard particles.count < maxParticles + World.particleHeadroom else { return }
        // Drip from somewhere that actually has snow above it.
        var i = Int(rnd() * Float(s.cells.count))
        for _ in 0..<6 where s.cells[min(i, s.cells.count - 1)] < 0.5 {
            i = Int(rnd() * Float(s.cells.count))
        }
        i = min(i, s.cells.count - 1)
        particles.append(Particle(p: Vec2(s.columnX(i), s.rect.minY + 1.5), v: .zero,
                                  r: 1.1 + rnd() * 0.6, phase: 0.4 + rnd() * 0.8,
                                  alpha: 0.6, kind: .drop, life: 8, ignoreID: s.id))
    }

    func spawnSpindrift(_ s: Surface, column i: Int) {
        guard particles.count < maxParticles else { return }
        s.cells[i] -= 0.5
        particles.append(Particle(p: Vec2(s.columnX(i), s.rect.minY - s.cells[i] - 1),
                                  v: Vec2(wind, -30 - rnd() * 40), r: 0.9, phase: rnd() * 6.28,
                                  alpha: 0.7, kind: .flake, life: 60))
    }

    /// Melting, settling to the angle of repose, sloughing off edges, spindrift.
    func settle(_ s: Surface, _ dt: Float) {
        let n = s.cells.count
        guard n > 0 else { return }

        // Thaw.
        var melt: Float = config.snowing ? 0 : World.thawRate
        if s.clearing { melt = max(melt, 40) }
        let warmMelt = s.warm && config.warmWindowsMelt && !s.isFloor
        if warmMelt { melt += World.warmMeltRate }
        if melt > 0 {
            var water: Float = 0
            var any = false
            for i in 0..<n where s.cells[i] > 0 {
                let m = min(s.cells[i], melt * dt)
                s.cells[i] -= m
                water += m
                any = any || s.cells[i] > 0
            }
            if warmMelt { s.meltWater += water * cellW * (World.warmMeltRate / melt) }
            if s.clearing && !any {
                s.clearing = false
                for i in 0..<s.cover.count { s.cover[i] = 0 }
            }
        }
        if campfire != nil { meltByFire(s, dt) }
        while s.meltWater >= World.dropVolume {
            s.meltWater -= World.dropVolume
            spawnDrop(on: s)
        }

        // Angle of repose: steep steps avalanche sideways.
        let maxStep = World.reposeSlope * cellW
        if n > 1 {
            for _ in 0..<2 {
                for i in 0..<(n - 1) {
                    // Snow relaxes across the edge of a window in front too, so
                    // the visible part tapers instead of ending in a cliff.
                    var allowed = maxStep
                    if s.isFloor && deepSnowAllowed {
                        let low = min(s.cells[i], s.cells[i + 1])
                        if low > 30 { allowed += (low - 30) * 0.6 }
                    }
                    let d = s.cells[i] - s.cells[i + 1]
                    if d > allowed {
                        let t = (d - allowed) * 0.5
                        s.cells[i] -= t; s.cells[i + 1] += t
                    } else if d < -allowed {
                        let t = (-d - allowed) * 0.5
                        s.cells[i] += t; s.cells[i + 1] -= t
                    }
                }
            }
        }

        // Hard cap. Drifts never grow past it, whatever route the snow took to
        // get there; on a window the excess spills off the nearer corner, on the
        // ground it settles away. Only a buried desktop is exempt.
        if s.isFloor {
            if !deepSnowAllowed {
                let cap = config.maxFloorDepth
                for i in 0..<n where s.cells[i] > cap {
                    // Compacts quickly but smoothly, rather than popping.
                    s.cells[i] = max(cap, s.cells[i] - max(60 * dt, (s.cells[i] - cap) * 4 * dt))
                }
            }
        } else {
            let cap = config.maxWindowDepth
            for i in 0..<n where s.cells[i] > cap {
                let excess = (s.cells[i] - cap) * cellW
                s.cells[i] = cap
                if i < n / 2 { s.edgeLossL += excess } else { s.edgeLossR += excess }
            }
        }

        // Window edges can't hold a tall cliff: excess slides off the corners.
        if !s.isFloor {
            let edgeMax = maxStep * 1.5
            if s.cells[0] > edgeMax {
                s.edgeLossL += (s.cells[0] - edgeMax) * cellW
                s.cells[0] = edgeMax
            }
            if s.cells[n - 1] > edgeMax {
                s.edgeLossR += (s.cells[n - 1] - edgeMax) * cellW
                s.cells[n - 1] = edgeMax
            }
            // Never more than a handful of clumps per frame; the rest waits.
            s.edgeLossL = min(s.edgeLossL, 600)
            s.edgeLossR = min(s.edgeLossR, 600)
            while s.edgeLossL >= 6 {
                s.edgeLossL -= 6
                spawnClump(at: Vec2(s.rect.minX - 2, s.rect.minY - 1),
                           v: Vec2(-12 - rnd() * 15, 5), volume: 6, ignore: s.id)
            }
            while s.edgeLossR >= 6 {
                s.edgeLossR -= 6
                spawnClump(at: Vec2(s.rect.maxX + 2, s.rect.minY - 1),
                           v: Vec2(12 + rnd() * 15, 5), volume: 6, ignore: s.id)
            }
        }

        // Strong gusts lift powder off the crest of drifts.
        let aw = abs(wind)
        if aw > 80 && !config.reducedMotion {
            var k = Float(n) * dt * 0.02 * (aw - 80) / 40
            while k > 0 {
                if rnd() < k {
                    let i = min(n - 1, Int(rnd() * Float(n)))
                    if s.cells[i] > 2 && !s.occluded[i] { spawnSpindrift(s, column: i) }
                }
                k -= 1
            }
        }
    }

    /// Deep ground snow is only allowed while the desktop is buried and being dug out.
    var deepSnowAllowed: Bool { buried || buryTime > 0 }
}
