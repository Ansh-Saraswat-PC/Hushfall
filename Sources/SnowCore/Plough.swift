import Foundation

public enum Vehicle: Equatable {
    /// Big orange plough truck with a blower chute. Digs out a buried desktop.
    case truck
    /// Little tracked snowcat with a front blade. Tidies the Dock.
    case snowcat
}

/// A plough driving along the ground of a screen, or along the top of a window.
public struct Plough {
    /// Centre of the vehicle, global x.
    public internal(set) var x: Float
    /// +1 drives right, -1 drives left.
    public let dir: Float
    public let vehicle: Vehicle
    public let scale: Float
    /// The ground (negative ids) or window it drives along.
    public let surfaceID: Int
    /// Position along that surface from its left edge, so a window can be
    /// dragged with a snowcat on it.
    var localX: Float = 0
    /// Height of the surface last step (for the puff if its window vanishes).
    var lastY: Float = 0
    public var onWindow: Bool { surfaceID >= 0 }
    var speed: Float = 60
    var travelled: Float = 0
    var t: Float = 0
    var smokeTimer: Float = 0
    var plumeCarry: Float = 0

    var rear: Float { (vehicle == .truck ? Truck.rear : Snowcat.rear) * scale }
    var front: Float { (vehicle == .truck ? Truck.front : Snowcat.front) * scale }
}

/// One drawn piece of a vehicle or decoration, in local points (x forward, y down, 0 = ground).
struct Part {
    let kind: Float
    let x: Float, y: Float, w: Float, h: Float
    let color: SIMD4<Float>
    let rot: Float
    let extra: SIMD2<Float>
}

// Table helper: P(kind, x, y, w, h, r, g, b, ...). Kept to one part per line so the
// shapes are easy to tweak.
func P(_ k: Float, _ x: Float, _ y: Float, _ w: Float, _ h: Float,
       _ r: Float, _ g: Float, _ b: Float, a: Float = 1,
       rot: Float = 0, ex: Float = 0, ey: Float = 0) -> Part {
    Part(kind: k, x: x, y: y, w: w, h: h, color: SIMD4(r, g, b, a), rot: rot, extra: SIMD2(ex, ey))
}

/// A municipal plough truck with a sander body, facing right.
enum Truck {
    static let rear: Float = -72          // the swept region runs from here…
    static let front: Float = 86          // …to the blade's leading edge
    static let wheelR: Float = 13
    static let wheels: [Float] = [-52, -30, 38]
    static let chute = Vec2(84, -44)      // thrown snow leaves over the top of the blade
    static let exhaust = Vec2(-4, -82)
    static let beacons = [Vec2(12, -76), Vec2(26, -76)]
    static let headlight = Vec2(61, -38)

    static let parts: [Part] = [
        P(Prim.rect, -4, -64, 4, 30, 0.60, 0.62, 0.66, ex: 1.5, ey: 0.3),               // exhaust stack
        P(Prim.rect, -4, -80, 6, 3, 0.20, 0.20, 0.22, ex: 1),                             // stack cap
        P(Prim.circle, -36, -63, 72, 15, 0.93, 0.95, 0.98, ey: 0.25),                   // load of grit and snow
        P(Prim.circle, -26, -68, 40, 12, 0.96, 0.97, 0.99, ey: 0.2),
        P(Prim.circle, -50, -66, 30, 10, 0.94, 0.95, 0.98, ey: 0.2),
        P(Prim.trap, -36, -42, 66, 34, 0.97, 0.60, 0.10, ex: 1.12),                       // sander body
        P(Prim.rect, -36, -59, 76, 4, 0.82, 0.46, 0.06, ex: 1),                           // top rail
        P(Prim.rect, -58, -41, 3, 28, 0.86, 0.50, 0.07, ex: 1),                           // ribs
        P(Prim.rect, -44, -41, 3, 28, 0.86, 0.50, 0.07, ex: 1),
        P(Prim.rect, -30, -41, 3, 28, 0.86, 0.50, 0.07, ex: 1),
        P(Prim.rect, -16, -41, 3, 28, 0.86, 0.50, 0.07, ex: 1),
        P(Prim.rect, -70, -42, 4, 32, 0.80, 0.44, 0.05, ex: 1),                           // tailgate
        P(Prim.rect, -8, -20, 134, 7, 0.16, 0.17, 0.20, ex: 2),                           // chassis
        P(Prim.rect, 6, -21, 20, 9, 0.66, 0.68, 0.72, ex: 4, ey: 0.6),                    // fuel tank
        P(Prim.rect, -41, -27, 50, 5, 0.12, 0.12, 0.14, ex: 2.5),                         // mudguards
        P(Prim.rect, 38, -27, 32, 5, 0.12, 0.12, 0.14, ex: 2.5),
        P(Prim.rect, -67, -16, 3, 16, 0.08, 0.08, 0.09, ex: 1),                           // mudflap
        P(Prim.trap, 18, -46, 36, 44, 0.97, 0.60, 0.10, ex: 0.86, ey: 3),                  // cab
        P(Prim.rect, 19, -69, 32, 4, 0.85, 0.50, 0.07, ex: 1.5),                          // roof
        P(Prim.rect, 19, -73, 26, 3.5, 0.15, 0.15, 0.17, ex: 1.5),                        // light bar
        P(Prim.trap, 21, -53, 24, 18, 0.55, 0.78, 0.95, ex: 0.80, ey: 3),                  // window
        P(Prim.rect, 16, -55, 2.5, 12, 1, 1, 1, a: 0.5, rot: 0.4, ex: 1),                 // glint
        P(Prim.rect, 30, -30, 1.6, 24, 0.80, 0.46, 0.06),                                 // door line
        P(Prim.rect, 24, -36, 5, 1.6, 0.70, 0.72, 0.76, ex: 0.8),                         // handle
        P(Prim.rect, 18, -13, 14, 3, 0.66, 0.68, 0.72, ex: 1),                            // step
        P(Prim.trap, 48, -30, 26, 22, 0.97, 0.60, 0.10, ex: 0.92, ey: -1),                 // hood
        P(Prim.rect, 61, -28, 4, 17, 0.14, 0.14, 0.16, ex: 1),                            // grille
        P(Prim.rect, 61, -33, 4, 1.4, 0.66, 0.68, 0.72),
        P(Prim.rect, 61, -28, 4, 1.4, 0.66, 0.68, 0.72),
        P(Prim.rect, 61, -23, 4, 1.4, 0.66, 0.68, 0.72),
        P(Prim.rect, 60, -38, 4, 5, 0.70, 0.72, 0.76, ex: 1),                             // headlight housing
        P(Prim.rect, 59, -15, 16, 5, 0.68, 0.70, 0.74, ex: 1.5, ey: 0.4),                 // bumper
        P(Prim.rect, 38, -54, 8, 1.5, 0.15, 0.15, 0.17),                                  // mirror arm
        P(Prim.rect, 42, -52, 3, 9, 0.15, 0.15, 0.17, ex: 1),                             // mirror
        P(Prim.rect, 69, -14, 14, 4, 0.20, 0.20, 0.23, ex: 1),                            // blade frame
        P(Prim.rect, 70, -22, 12, 2.5, 0.70, 0.72, 0.76, rot: -0.45, ex: 1),              // hydraulic ram
        P(Prim.trap, 80, -20, 10, 40, 0.86, 0.13, 0.12, ex: 1.5, ey: 4),                   // blade
        P(Prim.rect, 81, -31, 11, 2.6, 0.97, 0.97, 0.97, rot: -0.7),                      // warning stripes
        P(Prim.rect, 80.5, -20, 10, 2.6, 0.97, 0.97, 0.97, rot: -0.7),
        P(Prim.rect, 80, -9, 9, 2.6, 0.97, 0.97, 0.97, rot: -0.7),
        P(Prim.rect, 81, -1.5, 13, 3, 0.30, 0.32, 0.35, ex: 1),                           // cutting edge
        P(Prim.rect, 85, -52, 1.4, 24, 0.10, 0.10, 0.10),                                 // marker pole
        P(Prim.circle, 85, -65, 4, 7, 1, 0.50, 0.10),                                     // marker tip
        P(Prim.circle, -52, -13, 26, 26, 0.07, 0.07, 0.09),                               // tyres
        P(Prim.circle, -30, -13, 26, 26, 0.07, 0.07, 0.09),
        P(Prim.circle, 38, -13, 26, 26, 0.07, 0.07, 0.09),
        P(Prim.circle, -52, -13, 15, 15, 0.62, 0.64, 0.68, ey: 0.6),                      // rims
        P(Prim.circle, -30, -13, 15, 15, 0.62, 0.64, 0.68, ey: 0.6),
        P(Prim.circle, 38, -13, 15, 15, 0.62, 0.64, 0.68, ey: 0.6),
    ]
}

/// A little red piste-basher snowcat with a yellow blade, facing right.
enum Snowcat {
    static let rear: Float = -50
    static let front: Float = 57
    static let trackHalf: Float = 36      // half-length of the track belt's straight run
    static let bladeTop = Vec2(56, -36)
    static let exhaust = Vec2(-22, -58)
    static let beacons = [Vec2(3, -63), Vec2(17, -63)]
    static let headlight = Vec2(27, -40)

    static let parts: [Part] = [
        P(Prim.rect, -22, -50, 3, 14, 0.60, 0.62, 0.66, ex: 1.2),                       // exhaust
        P(Prim.rect, -48, -12, 10, 14, 0.55, 0.57, 0.60, ex: 2, ey: 0.3),                 // rear tiller
        P(Prim.rect, -53, -3, 4, 6, 0.40, 0.42, 0.45, ex: 1),                             // comb
        P(Prim.rect, 0, -11, 88, 22, 0.10, 0.10, 0.12, ex: 11),                           // track belt
        P(Prim.rect, 0, -11, 76, 12, 0.22, 0.22, 0.25, ex: 6),                            // track inner
        P(Prim.circle, -33, -11, 18, 18, 0.50, 0.52, 0.56, ey: 0.4),                      // sprockets
        P(Prim.circle, 33, -11, 18, 18, 0.50, 0.52, 0.56, ey: 0.4),
        P(Prim.circle, -33, -11, 7, 7, 0.20, 0.20, 0.23),
        P(Prim.circle, 33, -11, 7, 7, 0.20, 0.20, 0.23),
        P(Prim.circle, -17, -8, 11, 11, 0.42, 0.44, 0.48, ey: 0.4),                       // bogie wheels
        P(Prim.circle, -6, -8, 11, 11, 0.42, 0.44, 0.48, ey: 0.4),
        P(Prim.circle, 5, -8, 11, 11, 0.42, 0.44, 0.48, ey: 0.4),
        P(Prim.circle, 16, -8, 11, 11, 0.42, 0.44, 0.48, ey: 0.4),
        P(Prim.trap, -2, -28, 76, 12, 0.86, 0.13, 0.12, ex: 0.92),                         // hull
        P(Prim.rect, -2, -25, 74, 2.5, 0.97, 0.97, 0.97),                                 // decal stripe
        P(Prim.trap, -26, -38, 30, 10, 0.76, 0.11, 0.10, ex: 0.80, ey: -2),                // engine cover
        P(Prim.rect, -28, -39, 14, 1.4, 0.20, 0.08, 0.08),                                // vents
        P(Prim.rect, -28, -36, 14, 1.4, 0.20, 0.08, 0.08),
        P(Prim.trap, 8, -46, 38, 26, 0.90, 0.15, 0.13, ex: 0.84, ey: 4),                   // cab
        P(Prim.trap, 10, -49, 32, 16, 0.55, 0.78, 0.95, ex: 0.82, ey: 4),                  // windows
        P(Prim.rect, 6, -49, 2.4, 16, 0.90, 0.15, 0.13),                                  // pillar
        P(Prim.rect, 15, -51, 2, 9, 1, 1, 1, a: 0.5, rot: 0.4, ex: 1),                    // glint
        P(Prim.rect, 10, -60, 30, 3.5, 0.15, 0.15, 0.17, ex: 1.5),                        // roof + light bar
        P(Prim.rect, 26, -40, 3, 4, 0.70, 0.72, 0.76, ex: 1),                             // headlight housing
        P(Prim.rect, 41, -16, 14, 3.5, 0.20, 0.20, 0.23, ex: 1),                          // blade arm
        P(Prim.rect, 41, -24, 12, 2, 0.70, 0.72, 0.76, rot: -0.35, ex: 1),                // ram
        P(Prim.trap, 52, -18, 8, 36, 0.98, 0.78, 0.12, ex: 1.6, ey: 5),                    // blade
        P(Prim.rect, 55, -33, 12, 2.4, 0.15, 0.15, 0.17, rot: -0.15),                     // blade top lip
        P(Prim.rect, 53, -0.8, 10, 2.5, 0.30, 0.32, 0.35, ex: 1),                         // cutting edge
    ]
}

extension World {
    /// The mini snowcat: tidies the snowbank along the Dock on every screen.
    public func sendSnowcat() {
        launch(.snowcat, scale: 1)
    }

    /// Kept for compatibility: same as `sendSnowcat()`.
    public func callPlough() { sendSnowcat() }

    /// Small snowcats pop up on the snowiest windows and plough their tops clear.
    public func ploughWindows() {
        let busy = Set(ploughs.map { $0.surfaceID })
        let candidates = windows
            .filter { w in
                !busy.contains(w.id) && w.rect.w >= 160 && w.volume > 40
                    && Float(w.occluded.filter { !$0 }.count) > Float(w.cells.count) * 0.5
            }
            .sorted { $0.volume > $1.volume }
            .prefix(World.maxWindowPloughs)
        for w in candidates {
            var pl = Plough(x: 0, dir: 1, vehicle: .snowcat, scale: World.windowPloughScale, surfaceID: w.id)
            pl.localX = -pl.rear + 2                     // tail just inside the left edge
            pl.x = w.rect.minX + pl.localX
            pl.lastY = w.rect.minY
            ploughs.append(pl)
            landingPuff(at: Vec2(pl.x, w.rect.minY), impact: 400, width: 50, ignore: w.id)
        }
    }

    static let windowPloughScale: Float = 0.62
    static let maxWindowPloughs = 4

    private func launch(_ vehicle: Vehicle, scale: Float) {
        for f in floors where !ploughs.contains(where: { $0.surfaceID == f.id }) {
            let front = (vehicle == .truck ? Truck.front : Snowcat.front) * scale
            var pl = Plough(x: f.rect.minX - front - 30, dir: 1, vehicle: vehicle, scale: scale, surfaceID: f.id)
            pl.localX = pl.x - f.rect.minX
            ploughs.append(pl)
        }
    }

    /// The toy: a blizzard buries the whole desktop (Dock, icons, windows),
    /// then a big plough truck digs it out.
    public func buryDesktop() {
        ploughs.removeAll()
        buryTime = World.buryDuration
        buried = true
    }

    static let buryDuration: Float = 6

    public var isPloughing: Bool { !ploughs.isEmpty || buryTime > 0 }

    func updatePloughs(_ dt: Float) {
        if buryTime > 0 {
            buryTime -= dt
            fillForBury(dt)
            if buryTime <= 0 { launch(.truck, scale: 2) }
        } else if config.autoPlough && ploughs.isEmpty {
            autoPloughCheck -= dt
            if autoPloughCheck <= 0 {
                autoPloughCheck = 2
                // Out by itself when the bank (or a window's drift) is nearly
                // full, at most every 10 minutes.
                func average(_ s: Surface) -> Float { s.cells.reduce(0, +) / Float(max(1, s.cells.count)) }
                let deepGround = floors.contains { average($0) > config.maxFloorDepth * 0.85 }
                let deepWindows = windows.contains { $0.rect.w >= 160 && average($0) > config.maxWindowDepth * 0.7 }
                if (deepGround || deepWindows) && time - lastAutoPlough > 600 {
                    lastAutoPlough = time
                    if deepGround { sendSnowcat() }
                    if deepWindows { ploughWindows() }
                }
            }
        }

        guard !ploughs.isEmpty else { return }
        var keep: [Plough] = []
        for var pl in ploughs {
            guard let f = surfaceForAnchor(pl.surfaceID) else {
                // Its window closed under it: it vanishes in a puff of snow.
                landingPuff(at: Vec2(pl.x, pl.lastY), impact: 300, width: 40, ignore: Int.min)
                continue
            }
            drive(&pl, on: f, dt)
            let done: Bool
            if pl.onWindow {
                // Reaching the far end of the window, it disappears in a puff of snow.
                done = pl.localX + pl.front >= f.rect.w - 1
                if done { landingPuff(at: Vec2(pl.x + pl.front * 0.5, f.rect.minY), impact: 400, width: 50, ignore: f.id) }
            } else {
                let tail = pl.x + pl.dir * pl.rear
                done = pl.dir > 0 ? tail > f.rect.maxX + 30 : tail < f.rect.minX - 30
            }
            if !done { keep.append(pl) }
        }
        ploughs = keep
        if ploughs.isEmpty && buryTime <= 0 && buried {
            buried = false
            for f in floors { for i in 0..<f.cover.count { f.cover[i] = 0 } }
        }
    }

    /// Snow rises across each screen until only the menu bar is left showing.
    private func fillForBury(_ dt: Float) {
        for (k, f) in floors.enumerated() where k < screens.count {
            let depth = min(120, max(0, f.rect.minY - screens[k].topY - 24))
            let rise = min(1, (World.buryDuration - buryTime) / (World.buryDuration * 0.8))
            for i in 0..<f.cells.count {
                let fi = Float(i)
                // Rolling dunes, not a flat slab.
                let wave = 0.90 + 0.07 * sin(fi * 0.045 + Float(k) * 2) + 0.03 * sin(fi * 0.19)
                let goal = depth * wave * rise
                if f.cells[i] < goal {
                    f.cells[i] = min(goal, f.cells[i] + depth / 3 * dt * (0.8 + 0.4 * World.hash(i, 99)))
                }
                f.cover[i] = min(1, f.cover[i] + dt * 1.5)   // the Dock goes under first
            }
        }
    }

    private func drive(_ pl: inout Plough, on f: Surface, _ dt: Float) {
        let ground = f.rect.minY
        pl.x = f.rect.minX + pl.localX               // the window may have moved
        pl.lastY = ground
        let bladeX = pl.x + pl.dir * pl.front

        // Deep snow ahead slows it down; the big truck ploughs on regardless.
        let ahead = f.column(at: bladeX + pl.dir * 4).map { f.cells[$0] } ?? 0
        let top: Float = pl.vehicle == .truck ? 130 : (pl.onWindow ? 60 : 75)
        let target = max(top * 0.4, top - min(ahead, 200) * 0.35)
        pl.speed += (target - pl.speed) * min(1, 1.5 * dt)
        pl.localX += pl.dir * pl.speed * dt
        pl.x = f.rect.minX + pl.localX
        pl.travelled += pl.speed * dt
        pl.t += dt

        // Everything from the tail to the blade is scraped down to the road,
        // and the buried Dock underneath is uncovered.
        let a = pl.x + pl.dir * pl.rear
        let lo = min(a, bladeX), hi = max(a, bladeX)
        var load: Float = 0
        if hi > f.rect.minX && lo < f.rect.maxX {
            let i0 = max(0, Int(max(0, lo - f.rect.minX) / cellW))
            let i1 = min(f.cells.count - 1, Int((hi - f.rect.minX) / cellW))
            if i0 <= i1 {
                for i in i0...i1 {
                    load += f.cells[i] * cellW
                    f.cells[i] = 0
                    f.cover[i] = 0
                }
            }
        }
        // Anything in the way (a snowman, the tree, a present) is scooped up
        // and lobbed over the cab, landing safely behind.
        tossBodies(on: f, from: lo, to: hi + 8, dir: pl.dir, speed: pl.speed)

        // The blade rolls it into a berm just ahead. What won't fit goes up
        // the truck's chute, or spills over the snowcat's blade.
        var excess = load
        if let j = f.column(at: bladeX + pl.dir * 3) {
            let bermMax = (pl.vehicle == .truck ? 34 : 18) * pl.scale
            let room = max(0, bermMax - f.cells[j]) * cellW
            let into = min(room, load)
            f.cells[j] += into / cellW
            excess = load - into
        }
        pl.plumeCarry = min(pl.plumeCarry + excess, 6000)

        let throwsHard = pl.vehicle == .truck
        let clumpVol = max(throwsHard ? 9 : 5, pl.plumeCarry / 30)
        let mouth = throwsHard ? Truck.chute : Snowcat.bladeTop
        let from = Vec2(pl.x + pl.dir * mouth.x * pl.scale, ground + mouth.y * pl.scale)
        var thrown = 0
        while pl.plumeCarry >= clumpVol && thrown < 30 {
            pl.plumeCarry -= clumpVol
            thrown += 1
            // Thrown up and forward. It falls past the ground (into the ditch
            // beside the road), so it doesn't land back in front of the blade.
            let v = throwsHard
                ? Vec2(pl.dir * (40 + rnd() * 170), -(230 + rnd() * 250)) * (0.5 + 0.5 * pl.scale)
                : Vec2(pl.dir * (25 + rnd() * 60), -(50 + rnd() * 90))
            spawnClump(at: from + Vec2(rnd() * 4 - 2, rnd() * 4 - 2), v: v,
                       volume: clumpVol, ignore: f.id)
        }

        // Diesel exhaust.
        pl.smokeTimer -= dt
        if pl.smokeTimer <= 0 {
            pl.smokeTimer = 0.07 + rnd() * 0.06
            let ex = pl.vehicle == .truck ? Truck.exhaust : Snowcat.exhaust
            let e = Vec2(pl.x + pl.dir * ex.x * pl.scale, ground + ex.y * pl.scale)
            particles.append(Particle(p: e, v: Vec2(-pl.dir * pl.speed * 0.3 + wind * 0.3, -30 - rnd() * 15),
                                      r: (2.5 + rnd()) * pl.scale, phase: 0, alpha: 0.32, kind: .smoke,
                                      life: 1.8, tint: SIMD3(0.55, 0.57, 0.62)))
        }
    }

    func buildPloughInstances(_ out: inout [Instance]) {
        let t = Float(time.truncatingRemainder(dividingBy: 3600))
        for pl in ploughs {
            guard let f = surfaceForAnchor(pl.surfaceID) else { continue }
            // On a window whose top is hidden behind another window there, it's out of sight.
            if pl.onWindow, let i = f.column(at: pl.x), f.occluded[i] { continue }
            let bob = sin(pl.t * 14) * 0.5
            let p = Painter(origin: Vec2(pl.x, f.rect.minY - 0.5 + bob), mirror: pl.dir, scale: pl.scale)
            switch pl.vehicle {
            case .truck: drawTruck(p, pl, t, &out)
            case .snowcat: drawSnowcat(p, pl, t, &out)
            }
        }
    }

    private func drawTruck(_ p: Painter, _ pl: Plough, _ t: Float, _ out: inout [Instance]) {
        // Headlight beam goes behind the body.
        p.add(&out, Prim.glow, Truck.headlight.x + 56, Truck.headlight.y + 8, 140, 40, SIMD4(1, 0.9, 0.7, 0.28))
        for part in Truck.parts {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        // Tread blocks round each tyre and lug nuts on each rim turn with the wheels.
        let wheel = pl.travelled / (Truck.wheelR * pl.scale)
        let tread = SIMD4<Float>(0.15, 0.15, 0.17, 1), lug = SIMD4<Float>(0.35, 0.36, 0.40, 1)
        for wx in Truck.wheels {
            for k in 0..<12 {
                let a = wheel + Float(k) * Float.pi / 6
                p.add(&out, Prim.rect, wx + sin(a) * 11.8, -13 - cos(a) * 11.8, 3.4, 2.2, tread,
                      rot: a, extra: SIMD2(0.6, 0))
            }
            for k in 0..<5 {
                let a = wheel + Float(k) * Float.pi * 0.4
                p.add(&out, Prim.circle, wx + sin(a) * 4.2, -13 - cos(a) * 4.2, 1.8, 1.8, lug)
            }
            p.add(&out, Prim.circle, wx, -13, 4, 4, SIMD4(0.22, 0.22, 0.25, 1))
        }
        drawLamps(p, beacons: Truck.beacons, headlight: Truck.headlight, size: 6, t + pl.x * 0.001, &out)
    }

    private func drawSnowcat(_ p: Painter, _ pl: Plough, _ t: Float, _ out: inout [Instance]) {
        p.add(&out, Prim.glow, Snowcat.headlight.x + 44, Snowcat.headlight.y + 12, 100, 28, SIMD4(1, 0.9, 0.7, 0.25))
        for part in Snowcat.parts {
            p.add(&out, part.kind, part.x, part.y, part.w, part.h, part.color, rot: part.rot, extra: part.extra)
        }
        // Track cleats: the top run moves forward, the bottom run stays put on the ground.
        let pitch: Float = 5
        let len = Snowcat.trackHalf * 2
        let offset = (pl.travelled / pl.scale).truncatingRemainder(dividingBy: pitch)
        let cleat = SIMD4<Float>(0.34, 0.34, 0.38, 1)
        var k: Float = 0
        while k < len {
            let top = (k + offset).truncatingRemainder(dividingBy: len) - Snowcat.trackHalf
            let bottom = (k - offset + len).truncatingRemainder(dividingBy: len) - Snowcat.trackHalf
            p.add(&out, Prim.rect, top, -21.2, 2.6, 2, cleat, extra: SIMD2(0.6, 0))
            p.add(&out, Prim.rect, bottom, -0.9, 2.6, 2, cleat, extra: SIMD2(0.6, 0))
            k += pitch
        }
        drawLamps(p, beacons: Snowcat.beacons, headlight: Snowcat.headlight, size: 4.5, t + pl.x * 0.001, &out)
    }

    private func drawLamps(_ p: Painter, beacons: [Vec2], headlight: Vec2, size: Float, _ t: Float,
                           _ out: inout [Instance]) {
        // Amber beacons flash alternately, like a real light bar.
        for (k, b) in beacons.enumerated() {
            let flash = max(0, sin(t * 9 + Float(k) * Float.pi))
            p.add(&out, Prim.circle, b.x, b.y, size, size * 0.8,
                  SIMD4(1, 0.45 + 0.35 * flash, 0.08, 1), extra: SIMD2(0, 0.6))
            p.add(&out, Prim.glow, b.x, b.y, size * 11, size * 11, SIMD4(1, 0.6, 0.12, 0.9 * flash))
        }
        p.add(&out, Prim.circle, headlight.x, headlight.y, size * 0.6, size * 0.75,
              SIMD4(1, 0.97, 0.85, 1), extra: SIMD2(0, 0.5))
        p.add(&out, Prim.glow, headlight.x, headlight.y, size * 4.5, size * 4.5, SIMD4(1, 0.92, 0.7, 0.9))
    }
}
