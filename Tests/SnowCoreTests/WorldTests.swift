import XCTest
@testable import SnowCore

final class WorldTests: XCTestCase {
    private let screen = ScreenInfo(frame: Rect(x: 0, y: 0, w: 1440, h: 900), floorY: 830)

    private func makeWorld(_ configure: (inout SnowConfig) -> Void = { _ in }) -> World {
        var c = SnowConfig()
        c.windiness = 0
        c.warmWindowsMelt = false
        c.lightsOn = false
        c.treePlacement = .off
        c.autoPlough = false
        c.santaVisits = false
        configure(&c)
        let w = World(config: c, seed: 42)
        w.setScreens([screen])
        return w
    }

    private func run(_ w: World, seconds: Float, windows: [TrackedWindow] = []) {
        let dt: Float = 1.0 / 60
        for frame in 0..<Int(seconds * 60) {
            if frame % 2 == 0 { w.updateWindows(windows, dt: dt * 2) }
            w.step(dt: dt)
        }
    }

    private func surface(_ w: World, _ id: Int) -> Surface {
        w.surfaces.first { $0.id == id }!
    }

    func testSnowSettlesOnWindowTop() {
        let w = makeWorld { $0.intensity = 3 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))
        run(w, seconds: 60, windows: [win])
        let s = surface(w, 1)
        XCTAssertGreaterThan(s.volume, 100, "snow should accumulate")
        XCTAssertLessThanOrEqual(s.cells.max()!, w.config.maxWindowDepth + 0.001)
    }

    func testDriftHasRoundedEdges() {
        let w = makeWorld { $0.intensity = 3.5 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))
        run(w, seconds: 120, windows: [win])
        let s = surface(w, 1)
        let mid = s.cells[s.cells.count / 2]
        XCTAssertLessThan(s.cells[0], mid, "edges should taper (angle of repose)")
        XCTAssertLessThan(s.cells[s.cells.count - 1], mid)
        for i in 0..<(s.cells.count - 1) {
            XCTAssertLessThanOrEqual(abs(s.cells[i] - s.cells[i + 1]), World.reposeSlope * 2 * 1.5 + 0.5)
        }
    }

    func testOccludedTopGetsNoSnowAndTapersAtTheBorder() {
        let w = makeWorld { $0.intensity = 3.5 }
        let front = TrackedWindow(id: 1, rect: Rect(x: 200, y: 200, w: 400, h: 400))
        let back = TrackedWindow(id: 2, rect: Rect(x: 400, y: 350, w: 600, h: 300))
        run(w, seconds: 90, windows: [front, back])
        let s = surface(w, 2)
        // Back window columns from x=400..600 are under the front window: no snow
        // lands there, and only the repose spill reaches a little way in.
        for i in 0..<s.cells.count where s.columnX(i) < 560 {
            XCTAssertTrue(s.occluded[i])
            XCTAssertLessThan(s.cells[i], 1.0, "covered part should stay clear")
        }
        // No cliff where the visible part meets the front window's edge.
        let border = s.cells.indices.first { !s.occluded[$0] }!
        for i in border..<min(border + 20, s.cells.count - 1) {
            XCTAssertLessThanOrEqual(abs(s.cells[i] - s.cells[i + 1]), World.reposeSlope * 2 * 1.5 + 0.5)
        }
        XCTAssertLessThan(s.cells[border], s.cells[border + 25], "the drift tapers down toward the border")
        XCTAssertGreaterThan(s.volume, 50)
    }

    func testShakeKnocksSnowOff() {
        let w = makeWorld()
        let r = Rect(x: 300, y: 300, w: 600, h: 400)
        w.updateWindows([TrackedWindow(id: 1, rect: r)], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 10 }
        let before = s.volume
        let particlesBefore = w.particles.count

        // Violent shake: 60 pt jumps alternating direction at 30 Hz.
        var x: Float = 300
        for k in 0..<6 {
            x += (k % 2 == 0) ? 60 : -60
            w.updateWindows([TrackedWindow(id: 1, rect: Rect(x: x, y: 300, w: 600, h: 400))], dt: 1.0 / 30)
        }
        XCTAssertLessThan(s.volume, before * 0.2, "a hard shake should shed most of the snow")
        XCTAssertGreaterThan(w.particles.count, particlesBefore + 100)
    }

    func testGentleDragKeepsSnow() {
        let w = makeWorld()
        w.updateWindows([TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 10 }
        let before = s.volume
        for k in 1...30 {
            let x = 300 + Float(k) * 4   // 120 pt/s, steady
            w.updateWindows([TrackedWindow(id: 1, rect: Rect(x: x, y: 300, w: 600, h: 400))], dt: 1.0 / 30)
        }
        XCTAssertEqual(s.volume, before, accuracy: 0.01)
        XCTAssertEqual(s.rect.x, 420, "snow rides along with the window")
    }

    func testSpaceSwitchStashesAndRestoresSnow() {
        let w = makeWorld()
        let wins = (1...4).map { TrackedWindow(id: $0, rect: Rect(x: Float($0) * 100, y: 300, w: 300, h: 200)) }
        w.updateWindows(wins, dt: 1.0 / 30)
        for s in w.surfaces where !s.isFloor { for i in 0..<s.cells.count { s.cells[i] = 5 } }

        w.updateWindows([], dt: 1.0 / 30)         // all gone at once: a Space switch
        XCTAssertTrue(w.particles.isEmpty, "no avalanche on Space switch")

        w.updateWindows(wins, dt: 1.0 / 30)       // back again
        XCTAssertEqual(surface(w, 3).cells[10], 5, accuracy: 0.001)
    }

    func testClosingOneWindowDropsItsSnow() {
        let w = makeWorld()
        let a = TrackedWindow(id: 1, rect: Rect(x: 100, y: 300, w: 300, h: 200))
        let b = TrackedWindow(id: 2, rect: Rect(x: 600, y: 300, w: 300, h: 200))
        w.updateWindows([a, b], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 8 }
        w.updateWindows([b], dt: 1.0 / 30)
        XCTAssertGreaterThan(w.particles.filter { $0.kind == .clump }.count, 50)
    }

    func testRelaxationConservesSnowOnTheGround() {
        let w = makeWorld { $0.snowing = false; $0.accumulateOnFloor = true }
        let floor = w.surfaces.first { $0.isFloor }!
        floor.cells[100] = 20   // a spike, within the cap
        // Thaw is on when snowing == false, so measure over a single step and allow for it.
        let before = floor.volume
        w.step(dt: 1.0 / 60)
        let thaw = World.thawRate / 60 * Float(floor.cells.count) * 2
        XCTAssertEqual(floor.volume, before, accuracy: thaw + 0.5)
        XCTAssertLessThan(floor.cells[100], 20, "spike should spread out")
    }

    func testWarmWindowMeltsAndDrips() {
        let w = makeWorld { $0.snowing = true; $0.intensity = 0; $0.warmWindowsMelt = true }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400), focused: true)
        w.updateWindows([win], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 1 }   // shallow enough not to slough
        let before = s.volume
        var sawDrop = false
        for _ in 0..<(60 * 10) {
            w.step(dt: 1.0 / 60)
            if w.particles.contains(where: { $0.kind == .drop }) { sawDrop = true }
        }
        XCTAssertLessThan(s.volume, before)
        XCTAssertTrue(sawDrop, "melting snow should drip")
    }

    func testIdleWhenEverythingMelts() {
        let w = makeWorld { $0.snowing = false }
        run(w, seconds: 2)
        XCTAssertTrue(w.isIdle)
    }

    // MARK: Snowplough

    private func floorSurface(_ w: World) -> Surface { w.surfaces.first { $0.isFloor }! }

    private func runPlough(_ w: World, maxSeconds: Float = 60) -> Float {
        var t: Float = 0
        while t < maxSeconds {
            w.updateWindows([], dt: 1.0 / 60)
            w.step(dt: 1.0 / 60)
            t += 1.0 / 60
            if !w.isPloughing { break }
        }
        return t
    }

    func testPloughClearsTheGround() {
        let w = makeWorld { $0.snowing = false }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 20 }
        w.sendSnowcat()
        XCTAssertTrue(w.isPloughing)
        XCTAssertEqual(w.ploughs.first?.vehicle, .snowcat)
        let took = runPlough(w)
        XCTAssertFalse(w.isPloughing, "plough should finish its run (took \(took)s)")
        XCTAssertLessThan(f.volume, 200, "the ground should be scraped clear")
        XCTAssertGreaterThan(took, 8, "deep snow slows the truck")
    }

    func testPloughPushesABermAheadOfTheBlade() {
        let w = makeWorld { $0.snowing = false }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 8 }
        w.sendSnowcat()
        for _ in 0..<(60 * 4) { w.step(dt: 1.0 / 60) }
        let pl = w.ploughs[0]
        XCTAssertEqual(pl.vehicle, .snowcat)
        // The road from the tail to the blade is scraped clear…
        // (A few points behind the blade: the berm's foot may spill just past its edge.)
        for x in stride(from: pl.x + pl.rear + 2, to: pl.x + pl.front - 8, by: 4) {
            XCTAssertEqual(f.cells[f.column(at: x)!], 0, accuracy: 0.5, "road under the snowcat is clear")
        }
        XCTAssertEqual(f.cells[f.column(at: pl.x - 60)!], 0, accuracy: 0.5, "and stays clear behind it")
        // …and the snow it scraped rides in a berm just ahead of the blade,
        // taller than the untouched snow further on.
        let berm = stride(from: pl.x + pl.front, to: pl.x + pl.front + 24, by: 2)
            .compactMap { f.column(at: $0).map { f.cells[$0] } }.max() ?? 0
        let untouched = f.cells[f.column(at: pl.x + pl.front + 300)!]
        XCTAssertGreaterThan(berm, untouched + 3, "snow piles up in front of the blade")
    }

    func testBuryCoversTheWholeDesktopThenTheBigTruckDigsItOut() {
        let w = makeWorld { $0.snowing = false }
        w.buryDesktop()
        for _ in 0..<(60 * 5) { w.step(dt: 1.0 / 60) }
        let f = floorSurface(w)
        let mid = f.cells[f.cells.count / 2]
        XCTAssertGreaterThan(mid, 90, "the desktop is buried deep (got \(mid))")
        XCTAssertLessThanOrEqual(f.cells.max()!, 120.01, "but no deeper than the big truck can clear")
        XCTAssertTrue(f.cover.allSatisfy { $0 >= 0.99 }, "the Dock goes under too")
        XCTAssertFalse(f.occluded.contains(true))

        for _ in 0..<(60 * 2) { w.step(dt: 1.0 / 60) }
        XCTAssertEqual(w.ploughs.first?.vehicle, .truck, "a big truck comes to dig it out")
        XCTAssertEqual(w.ploughs.first?.scale ?? 0, 2, accuracy: 0.001)

        _ = runPlough(w, maxSeconds: 200)
        XCTAssertFalse(w.isPloughing)
        for _ in 0..<(60 * 2) { w.step(dt: 1.0 / 60) }
        XCTAssertLessThanOrEqual(f.cells.max()!, w.config.maxFloorDepth + 0.01, "no wall is left behind")
        XCTAssertTrue(f.cover.allSatisfy { $0 == 0 })
    }

    func testDeepGroundSnowOutsideBuryModeSettlesBackToTheCap() {
        let w = makeWorld { $0.intensity = 0 }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 300 }   // as if a dig-out had been interrupted
        for _ in 0..<(60 * 8) { w.step(dt: 1.0 / 60) }
        XCTAssertLessThanOrEqual(f.cells.max()!, w.config.maxFloorDepth + 0.01)
    }

    func testWindowDriftIsCappedInABlizzard() {
        let w = makeWorld { $0.intensity = 3.5 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 500, w: 700, h: 200))
        run(w, seconds: 180, windows: [win])
        let s = surface(w, 1)
        XCTAssertGreaterThan(s.cells.max()!, 10, "a real drift forms")
        XCTAssertLessThanOrEqual(s.cells.max()!, w.config.maxWindowDepth + 0.01, "but never past the cap")
        XCTAssertLessThanOrEqual(w.config.maxWindowDepth, 24)
        let floor = floorSurface(w)
        XCTAssertLessThanOrEqual(floor.cells.max()!, w.config.maxFloorDepth + 0.01, "the ground bank stays a band")
        XCTAssertLessThanOrEqual(w.config.maxFloorDepth, 24)
    }

    func testOversizedWindowDriftSpillsOffTheCorners() {
        let w = makeWorld { $0.intensity = 0 }
        w.updateWindows([TrackedWindow(id: 1, rect: Rect(x: 300, y: 500, w: 400, h: 200))], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 80 }
        w.step(dt: 1.0 / 60)
        XCTAssertLessThanOrEqual(s.cells.max()!, w.config.maxWindowDepth + 0.01)
        XCTAssertGreaterThan(w.particles.filter { $0.kind == .clump }.count, 10, "the excess tumbles off")
    }

    func testDepositDoesNotFlattenDeepSnow() {
        let w = makeWorld()
        let f = floorSurface(w)
        f.cells[50] = 300
        w.deposit(10, on: f, column: 50)
        XCTAssertEqual(f.cells[50], 300, accuracy: 0.001)
    }

    func testAutoPloughWhenTheGroundGetsDeep() {
        let w = makeWorld { $0.intensity = 0; $0.autoPlough = true }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = w.config.maxFloorDepth * 0.95 }
        for _ in 0..<(60 * 3) { w.step(dt: 1.0 / 60) }
        XCTAssertFalse(w.ploughs.isEmpty)
    }

    // MARK: Snowcats on window tops

    private func ploughWindows(_ w: World, _ wins: () -> [TrackedWindow], maxSeconds: Float = 60) -> Float {
        var t: Float = 0
        while t < maxSeconds {
            w.updateWindows(wins(), dt: 1.0 / 60)
            w.step(dt: 1.0 / 60)
            t += 1.0 / 60
            if !w.isPloughing { break }
        }
        return t
    }

    func testSnowcatPloughsAWindowTop() {
        let w = makeWorld { $0.snowing = false }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))
        w.updateWindows([win], dt: 1.0 / 60)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 15 }
        let before = s.volume
        w.ploughWindows()
        XCTAssertEqual(w.ploughs.count, 1)
        let pl = w.ploughs[0]
        XCTAssertTrue(pl.onWindow)
        XCTAssertLessThan(pl.scale, 1, "window snowcats are smaller")
        XCTAssertGreaterThanOrEqual(pl.x + pl.rear, win.rect.minX - 0.5, "it appears on the window, not off its edge")
        let took = ploughWindows(w, { [win] })
        XCTAssertFalse(w.isPloughing, "the run should finish (took \(took)s)")
        XCTAssertLessThan(s.volume, before * 0.15, "the window top should be cleared")
        XCTAssertTrue(w.floors.allSatisfy { $0.volume < before }, "spilled snow falls off, it isn't conjured")
    }

    func testOnlySnowyWindowsGetASnowcat() {
        let w = makeWorld { $0.snowing = false }
        let snowy = TrackedWindow(id: 1, rect: Rect(x: 100, y: 300, w: 500, h: 300))
        let bare = TrackedWindow(id: 2, rect: Rect(x: 800, y: 300, w: 500, h: 300))
        w.updateWindows([snowy, bare], dt: 1.0 / 60)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 12 }
        w.ploughWindows()
        XCTAssertEqual(w.ploughs.map { $0.surfaceID }, [1])
        w.ploughWindows()
        XCTAssertEqual(w.ploughs.count, 1, "one snowcat per window")
    }

    func testWindowSnowcatRidesAlongWhenTheWindowMoves() {
        let w = makeWorld { $0.snowing = false }
        var win = TrackedWindow(id: 1, rect: Rect(x: 200, y: 300, w: 700, h: 400))
        w.updateWindows([win], dt: 1.0 / 60)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 10 }
        w.ploughWindows()
        for _ in 0..<120 { w.updateWindows([win], dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        let offset = w.ploughs[0].x - win.rect.minX
        win.rect = Rect(x: 260, y: 360, w: 700, h: 400)   // a gentle drag
        for _ in 0..<2 { w.updateWindows([win], dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        XCTAssertEqual(w.ploughs.count, 1)
        XCTAssertEqual(w.ploughs[0].x - win.rect.minX, offset, accuracy: 4, "it stays put on the window")
    }

    func testWindowSnowcatVanishesWhenItsWindowCloses() {
        let w = makeWorld { $0.snowing = false }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))
        w.updateWindows([win], dt: 1.0 / 60)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 15 }
        w.ploughWindows()
        for _ in 0..<60 { w.updateWindows([win], dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        for _ in 0..<30 { w.updateWindows([], dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        XCTAssertTrue(w.ploughs.isEmpty)
    }

    func testAutoPloughVisitsDeepWindows() {
        let w = makeWorld { $0.snowing = false; $0.autoPlough = true }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 400))
        w.updateWindows([win], dt: 1.0 / 60)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = w.config.maxWindowDepth * 0.9 }
        for _ in 0..<(60 * 3) { w.updateWindows([win], dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        XCTAssertTrue(w.ploughs.contains { $0.onWindow })
    }

    // MARK: Freeze when idle

    func testIdleFreezeWaitsForTheTimeout() {
        var idle = IdleFreeze(minutes: 5)
        XCTAssertEqual(idle.update(idleSeconds: 60, frozen: false), .none)
        XCTAssertEqual(idle.update(idleSeconds: 299, frozen: false), .none)
        XCTAssertEqual(idle.update(idleSeconds: 300, frozen: false), .freeze)
        XCTAssertEqual(idle.update(idleSeconds: 400, frozen: true), .none, "freezes only once")
    }

    func testIdleFreezeThawsWhenYouComeBack() {
        var idle = IdleFreeze(minutes: 2)
        XCTAssertEqual(idle.update(idleSeconds: 130, frozen: false), .freeze)
        XCTAssertEqual(idle.update(idleSeconds: 0.5, frozen: true), .thaw)
        XCTAssertEqual(idle.update(idleSeconds: 1, frozen: true), .none, "only thaws once")

        var keep = IdleFreeze(minutes: 2, thawOnReturn: false)
        XCTAssertEqual(keep.update(idleSeconds: 130, frozen: false), .freeze)
        XCTAssertEqual(keep.update(idleSeconds: 0.5, frozen: true), .none, "left for you to scrape")
    }

    func testIdleFreezeOffAndLeavesManualFrostAlone() {
        var off = IdleFreeze(minutes: 0)
        XCTAssertEqual(off.update(idleSeconds: 100_000, frozen: false), .none)

        var idle = IdleFreeze(minutes: 5)
        // You froze the screen yourself: coming back to the Mac doesn't thaw it.
        XCTAssertEqual(idle.update(idleSeconds: 600, frozen: true), .none)
        XCTAssertEqual(idle.update(idleSeconds: 0.2, frozen: true), .none)
    }

    func testIdleFrostIsThinAndEven() {
        let w = makeWorld { $0.snowing = false }
        w.freezeScreen()
        for _ in 0..<(60 * 20) { w.step(dt: 1.0 / 60) }
        // Fully iced over everywhere after a while: the front is gentle, not ragged.
        XCTAssertGreaterThan(w.frost(at: Vec2(720, 450)), 0.9)
        XCTAssertGreaterThan(w.frost(at: Vec2(40, 40)), 0.9)
    }

    // MARK: Tree & lights

    private func treeOf(_ w: World) -> Body { w.tree! }

    func testTreeStandsOnFrontWindowAndCatchesSnow() {
        let w = makeWorld { $0.treePlacement = .window; $0.intensity = 3.5 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 400, w: 600, h: 300), focused: true)
        run(w, seconds: 40, windows: [win])
        let t = treeOf(w)
        XCTAssertTrue(t.isResting)
        XCTAssertEqual(t.support, 1)
        XCTAssertEqual(t.pos.y, 400, accuracy: 0.5)
        XCTAssertEqual(t.pos.x, 300 + 0.78 * 600, accuracy: 0.5)
        XCTAssertGreaterThan(t.snow, 0.05, "branches collect snow")
    }

    func testTheTreeIsNotStuckToItsWindowButFrictionCarriesIt() {
        let w = makeWorld { $0.treePlacement = .window; $0.snowing = false }
        var win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 300), focused: true)
        run(w, seconds: 0.5, windows: [win])
        let start = treeOf(w).pos
        // A steady drag, 120 pt right and 80 pt down: it rides along.
        for _ in 0..<20 {
            win.rect.x += 6
            win.rect.y += 4
            w.updateWindows([win], dt: 1.0 / 30)
            w.step(dt: 1.0 / 60)
            w.step(dt: 1.0 / 60)
        }
        run(w, seconds: 0.3, windows: [win])
        let t = treeOf(w)
        XCTAssertTrue(t.isResting, "a steady drag down doesn't make it hop")
        XCTAssertEqual(t.support, 1)
        XCTAssertEqual(t.pos.x, start.x + 120, accuracy: 4)
        XCTAssertEqual(t.pos.y, start.y + 80, accuracy: 0.5)
    }

    func testTreeFallsWhenItsWindowCloses() {
        let w = makeWorld { $0.treePlacement = .window; $0.snowing = false }
        let a = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 300), focused: true)
        let b = TrackedWindow(id: 2, rect: Rect(x: 0, y: 100, w: 200, h: 100))
        run(w, seconds: 0.5, windows: [a, b])
        let x = treeOf(w).pos.x
        run(w, seconds: 3, windows: [b])
        XCTAssertEqual(treeOf(w).pos.x, x, accuracy: 1)
        XCTAssertEqual(treeOf(w).pos.y, screen.floorY, accuracy: 1, "tree lands on the ground")
        XCTAssertEqual(treeOf(w).support, -1)
    }

    func testTheTreeLandsOnALowerWindowBeforeTheGround() {
        let w = makeWorld { $0.treePlacement = .window; $0.snowing = false }
        let top = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 200), focused: true)
        let below = TrackedWindow(id: 2, rect: Rect(x: 200, y: 600, w: 800, h: 200))
        run(w, seconds: 0.5, windows: [top, below])
        let x = treeOf(w).pos.x
        run(w, seconds: 0.05, windows: [below])          // the top window closes
        XCTAssertTrue(treeOf(w).isAirborne)
        run(w, seconds: 2, windows: [below])
        XCTAssertEqual(treeOf(w).support, 2, "caught by the window below")
        XCTAssertEqual(treeOf(w).pos.y, 600, accuracy: 0.5)
        XCTAssertEqual(treeOf(w).pos.x, x, accuracy: 1)
    }

    func testTheTreeFallsPastAWindowWhoseTopIsHidden() {
        let w = makeWorld { $0.treePlacement = .window; $0.snowing = false }
        let top = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 200), focused: true)
        // The middle window's top edge is hidden behind a window in front of it.
        let cover = TrackedWindow(id: 3, rect: Rect(x: 600, y: 500, w: 400, h: 60))
        let hidden = TrackedWindow(id: 2, rect: Rect(x: 200, y: 520, w: 800, h: 200))
        run(w, seconds: 0.5, windows: [top, cover, hidden])
        run(w, seconds: 2, windows: [cover, hidden])
        XCTAssertNotEqual(treeOf(w).support, 2, "a hidden top edge can't catch it")
        XCTAssertEqual(treeOf(w).support, 3, "the window in front of it does")
    }

    func testTheTreeCanBePickedUpAndThrown() {
        let w = makeWorld { $0.treePlacement = .ground; $0.snowing = false }
        run(w, seconds: 0.2)
        let t0 = treeOf(w)
        XCTAssertEqual(w.body(at: t0.pos - Vec2(0, 50)), t0.id, "click on the branches")
        XCTAssertEqual(w.grabBody(at: t0.pos - Vec2(0, 50)), t0.id)
        for k in 1...30 {
            w.dragGrabbed(to: t0.pos - Vec2(Float(k) * 15, 50 + Float(k) * 10), dt: 1.0 / 60)
            w.step(dt: 1.0 / 60)
        }
        XCTAssertEqual(treeOf(w).pos.x, t0.pos.x - 450, accuracy: 0.5, "it follows the pointer")
        XCTAssertTrue(treeOf(w).grabbed)
        w.releaseGrabbed(velocity: Vec2(-300, -200))
        XCTAssertTrue(treeOf(w).isAirborne)
        run(w, seconds: 3)
        XCTAssertTrue(treeOf(w).isResting, "it lands")
        XCTAssertLessThan(treeOf(w).pos.x, t0.pos.x - 450, "thrown onward")
    }

    func testShakingTheWindowRocksTheTree() {
        let w = makeWorld { $0.treePlacement = .window; $0.snowing = false }
        var x: Float = 300
        run(w, seconds: 0.5, windows: [TrackedWindow(id: 1, rect: Rect(x: x, y: 300, w: 900, h: 300), focused: true)])
        var maxLean: Float = 0
        for k in 0..<30 {
            x += (k / 3) % 2 == 0 ? 40 : -40
            w.updateWindows([TrackedWindow(id: 1, rect: Rect(x: x, y: 300, w: 900, h: 300), focused: true)], dt: 1.0 / 30)
            w.step(dt: 1.0 / 60); w.step(dt: 1.0 / 60)
            maxLean = max(maxLean, abs(treeOf(w).angle))
        }
        XCTAssertGreaterThan(maxLean, 0.1)
        run(w, seconds: 6, windows: [TrackedWindow(id: 1, rect: Rect(x: x, y: 300, w: 900, h: 300), focused: true)])
        XCTAssertLessThan(abs(treeOf(w).angle), 0.02, "the spring settles")
    }

    func testLightsDrawAStrandOnEveryScreen() {
        let w = makeWorld { $0.lightsOn = true; $0.snowing = false }
        w.setScreens([screen, ScreenInfo(frame: Rect(x: 1440, y: 0, w: 1920, h: 1080), floorY: 1080)])
        var out: [Instance] = []
        w.buildInstances(into: &out)
        let bulbs = out.filter { $0.kind == Prim.bulb }
        XCTAssertEqual(bulbs.count, Int((1440.0 / 32.0).rounded(.up)) + Int((1920.0 / 32.0).rounded(.up)))
        XCTAssertFalse(w.isIdle, "lit lights keep the app drawing")
        for b in bulbs { XCTAssertGreaterThanOrEqual(b.extra.x, 0); XCTAssertLessThanOrEqual(b.extra.x, 1) }
    }

    func testEveryLightPatternStaysInRange() {
        let w = makeWorld()
        for pattern in LightPattern.allCases {
            w.config.lightPattern = pattern
            for i in 0..<50 {
                for k in 0..<40 {
                    let v = w.lightLevel(i, Float(k) * 0.37)
                    XCTAssertTrue((0...1).contains(v), "\(pattern) gave \(v)")
                }
            }
        }
    }

    // MARK: Freeze the screen

    func testFrostCreepsInFromTheEdgesAndCoversTheScreen() {
        let w = makeWorld { $0.intensity = 0 }
        w.freezeScreen()
        XCTAssertTrue(w.frostActive)
        for _ in 0..<(60 * 4) { w.step(dt: 1.0 / 60) }
        XCTAssertGreaterThan(w.frost(at: Vec2(4, 450)), 0.2, "the edge has started to ice over")
        XCTAssertEqual(w.frost(at: Vec2(720, 450)), 0, "the middle hasn't yet")
        for _ in 0..<(60 * 12) { w.step(dt: 1.0 / 60) }
        XCTAssertGreaterThan(w.frost[0].coverage, 0.9)
        XCTAssertEqual(w.frost[0].bytes.count, w.frost[0].cols * w.frost[0].rows)
    }

    func testScrapingClearsAStripThatStaysClear() {
        let w = makeWorld { $0.intensity = 0 }
        w.freezeScreen()
        for _ in 0..<(60 * 16) { w.step(dt: 1.0 / 60) }
        w.scrapeFrost(from: Vec2(300, 450), to: Vec2(1100, 450), radius: 28)
        XCTAssertLessThan(w.frost(at: Vec2(700, 450)), 0.05)
        XCTAssertGreaterThan(w.frost(at: Vec2(700, 300)), 0.9, "only the stroke is scraped")
        for _ in 0..<(60 * 3) { w.step(dt: 1.0 / 60) }
        XCTAssertLessThan(w.frost(at: Vec2(700, 450)), 0.05, "scraped glass refreezes only slowly")
    }

    func testThawMeltsTheFrostAway() {
        let w = makeWorld { $0.intensity = 0 }
        w.freezeScreen()
        for _ in 0..<(60 * 12) { w.step(dt: 1.0 / 60) }
        w.thawScreen()
        XCTAssertEqual(w.frostState, .thawing)
        var events: [WorldEvent] = []
        for _ in 0..<(60 * 6) { w.step(dt: 1.0 / 60); events += w.drainEvents() }
        XCTAssertEqual(w.frostState, .off)
        XCTAssertTrue(w.frost.isEmpty)
        XCTAssertTrue(events.contains(.frostCleared))
    }

    // MARK: Santa and presents

    private func stacks(_ w: World) -> [Body] { w.bodies.filter { $0.kind == .stack } }

    func testSantaHoversAndHisElvesBuildASnowmanOnAWindow() {
        let w = makeWorld { $0.intensity = 0 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 400, w: 800, h: 300))
        w.updateWindows([win], dt: 1.0 / 30)
        w.callSanta()
        XCTAssertNotNil(w.santa)
        var events: [WorldEvent] = []
        var sawHover = false
        for frame in 0..<(60 * 25) {
            if frame % 2 == 0 { w.updateWindows([win], dt: 1.0 / 30) }
            w.step(dt: 1.0 / 60)
            events += w.drainEvents()
            if let s = w.santa, s.phase == .hovering { sawHover = true }
        }
        XCTAssertTrue(sawHover, "he stops to build")
        XCTAssertNil(w.santa, "and flies on")
        let men = stacks(w).filter { $0.complete }
        XCTAssertEqual(men.count, 1, "three dropped balls stacked into a snowman")
        XCTAssertEqual(men.first?.support, 1, "on the window")
        XCTAssertEqual(men.first?.pos.y ?? 0, 400, accuracy: 1)
        XCTAssertEqual(w.presents.count, 1)
        XCTAssertEqual(w.presents.first?.support, 1, "and a present beside it")
        XCTAssertTrue(events.contains(.santaArrived))
        XCTAssertTrue(events.contains { if case .snowmanBuilt = $0 { return true } else { return false } })
        XCTAssertTrue(events.contains { if case .presentLanded = $0 { return true } else { return false } })
    }

    func testClickingAPresentOpensIt() {
        let w = makeWorld { $0.intensity = 0 }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 400, w: 800, h: 300))
        w.updateWindows([win], dt: 1.0 / 30)
        w.dropPresent(at: Vec2(600, 200), vx: 0)
        run(w, seconds: 2, windows: [win])
        let pr = w.presents[0]
        XCTAssertTrue(pr.isResting)
        let middle = pr.pos - Vec2(0, 9)
        XCTAssertEqual(w.present(at: middle), pr.id)
        XCTAssertNil(w.present(at: middle + Vec2(60, 0)), "misses don't count")
        _ = w.drainEvents()
        XCTAssertTrue(w.openPresent(id: pr.id))
        XCTAssertFalse(w.openPresent(id: pr.id), "only opens once")
        XCTAssertNil(w.present(at: middle), "an open present can't be clicked again")
        XCTAssertGreaterThan(w.particles.filter { $0.kind == .sparkle }.count, 20)
        XCTAssertTrue(w.drainEvents().contains(.presentOpened(id: pr.id, at: middle)))
        run(w, seconds: 2, windows: [win])
        XCTAssertTrue(w.presents.isEmpty)
    }

    func testAPresentRidesItsWindowAndFallsWhenItCloses() {
        let w = makeWorld { $0.intensity = 0 }
        var a = TrackedWindow(id: 1, rect: Rect(x: 300, y: 400, w: 800, h: 300))
        let b = TrackedWindow(id: 2, rect: Rect(x: 0, y: 100, w: 200, h: 100))
        w.updateWindows([a, b], dt: 1.0 / 30)
        w.dropPresent(at: Vec2(600, 200), vx: 0)
        run(w, seconds: 2, windows: [a, b])
        let x = w.presents[0].pos.x
        for _ in 0..<10 {
            a.rect.x += 4
            w.updateWindows([a, b], dt: 1.0 / 30)
            w.step(dt: 1.0 / 60); w.step(dt: 1.0 / 60)
        }
        run(w, seconds: 0.3, windows: [a, b])
        XCTAssertEqual(w.presents[0].pos.x, x + 40, accuracy: 2, "friction carries it along")
        run(w, seconds: 3, windows: [b])
        XCTAssertTrue(w.presents[0].isResting)
        XCTAssertEqual(w.presents[0].pos.y, screen.floorY, accuracy: 1, "it fell to the ground")
    }

    // MARK: Campfire

    func testCampfireMeltsSnowAboveItButNotFarAway() {
        let w = makeWorld { $0.intensity = 0 }
        let near = TrackedWindow(id: 1, rect: Rect(x: 40, y: 500, w: 400, h: 200))
        let far = TrackedWindow(id: 2, rect: Rect(x: 950, y: 500, w: 400, h: 200))
        w.updateWindows([near, far], dt: 1.0 / 30)
        for s in w.surfaces where !s.isFloor { for i in 0..<s.cells.count { s.cells[i] = 10 } }
        // Let the drifts round off at their corners first, then light the fire.
        run(w, seconds: 3, windows: [near, far])
        w.config.campfireOn = true
        let nearBefore = surface(w, 1).volume, farBefore = surface(w, 2).volume
        var dripped = false, embers = false
        for frame in 0..<(60 * 30) {
            if frame % 2 == 0 { w.updateWindows([near, far], dt: 1.0 / 30) }
            w.step(dt: 1.0 / 60)
            if w.particles.contains(where: { $0.kind == .drop }) { dripped = true }
            if w.particles.contains(where: { $0.kind == .ember }) { embers = true }
        }
        XCTAssertNotNil(w.campfire)
        XCTAssertLessThan(surface(w, 1).volume, nearBefore * 0.7, "snow above the fire melts")
        XCTAssertEqual(surface(w, 2).volume, farBefore, accuracy: farBefore * 0.02, "snow far away doesn't")
        XCTAssertTrue(dripped, "the meltwater drips")
        XCTAssertTrue(embers, "the fire throws up embers")
    }

    func testCampfireKeepsAClearingAndGoesOut() {
        let w = makeWorld { $0.intensity = 0; $0.campfireOn = true }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 20 }
        for _ in 0..<(60 * 10) { w.step(dt: 1.0 / 60) }
        let x = w.campfire!.base.x
        XCTAssertLessThan(f.cells[f.column(at: x)!], 1, "a clearing around the hearth")
        XCTAssertEqual(f.cells[f.column(at: x + 400)!], 20, accuracy: 0.5)
        w.config.campfireOn = false
        w.step(dt: 1.0 / 60)
        XCTAssertNil(w.campfire)
    }

    // MARK: Snowballs and snowmen

    private func roll(_ w: World, from a: Float, to b: Float, back: Float? = nil, y: Float) {
        let frames = 60
        for k in 0...frames {
            let x = a + (b - a) * Float(k) / Float(frames)
            w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(x, y), rolling: true))
        }
        if let back {
            for k in 0...frames {
                let x = b + (back - b) * Float(k) / Float(frames)
                w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(x, y), rolling: true))
            }
        }
        w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(back ?? b, y), rolling: false))
    }

    func testRollingASnowballGrowsIt() {
        let w = makeWorld { $0.intensity = 0 }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 12 }
        let before = f.volume
        roll(w, from: 200, to: 500, y: screen.floorY - 10)
        XCTAssertNil(w.rollingBall)
        XCTAssertEqual(stacks(w).count, 1)
        XCTAssertGreaterThan(stacks(w)[0].balls[0], 8, "the ball picked up snow as it rolled")
        XCTAssertLessThan(f.volume, before, "and that snow came out of the drift")
        XCTAssertTrue(stacks(w)[0].isResting)
    }

    func testThreeStackedSnowballsMakeASnowman() {
        let w = makeWorld { $0.intensity = 0 }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 12 }
        let y = screen.floorY - 10
        roll(w, from: 200, to: 500, y: y)
        // Let go a little to one side: close enough still counts.
        roll(w, from: 700, to: 900, back: 522, y: y)
        XCTAssertEqual(stacks(w).count, 1)
        XCTAssertEqual(stacks(w)[0].balls.count, 2, "dropped beside the first ball, it goes on top")
        _ = w.drainEvents()
        roll(w, from: 1000, to: 1150, back: 480, y: y)
        XCTAssertTrue(stacks(w)[0].complete)
        XCTAssertTrue(w.drainEvents().contains { if case .snowmanBuilt = $0 { return true } else { return false } })
        var out: [Instance] = []
        w.buildInstances(into: &out)
        XCTAssertTrue(out.contains { $0.kind == Prim.triangle }, "it has a carrot nose")
    }

    func testThinSnowIsEnoughToStartASnowball() {
        let w = makeWorld { $0.intensity = 0 }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 0.8 }
        w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(400, screen.floorY - 2), rolling: true))
        XCTAssertNotNil(w.rollingBall, "a thin layer is enough to get a ball going")
    }

    func testABallLetGoFarAwayStartsItsOwnStack() {
        let w = makeWorld { $0.intensity = 0 }
        let f = floorSurface(w)
        for i in 0..<f.cells.count { f.cells[i] = 12 }
        let y = screen.floorY - 10
        roll(w, from: 200, to: 400, y: y)
        roll(w, from: 700, to: 1000, y: y)
        XCTAssertEqual(stacks(w).map { $0.balls.count }, [1, 1])
    }

    /// A snowman (or a stack of balls) standing on a surface.
    @discardableResult
    private func standing(_ w: World, _ balls: [Float], at x: Float, on id: Int) -> Int {
        let s = w.surfaces.first { $0.id == id }!
        return w.addBody(.stack, at: Vec2(x, s.rect.minY - s.cells[s.column(at: x)!] * 0.5),
                         balls: balls, restingOn: s)
    }

    func testDroppingABallOntoAStackPutsItOnTop() {
        let w = makeWorld { $0.intensity = 0 }
        standing(w, [15, 11], at: 600, on: -1)
        w.addBody(.stack, at: Vec2(603, screen.floorY - 120), balls: [8])
        _ = w.drainEvents()
        run(w, seconds: 1.5)
        XCTAssertEqual(stacks(w).count, 1)
        XCTAssertTrue(stacks(w)[0].complete)
        XCTAssertTrue(w.drainEvents().contains { if case .snowmanBuilt = $0 { return true } else { return false } })
    }

    func testDraggingABallOverAStackAndLettingGoStacksIt() {
        let w = makeWorld { $0.intensity = 0 }
        let ball = standing(w, [9], at: 300, on: -1)
        standing(w, [15, 11], at: 700, on: -1)
        let grip = w.body(id: ball)!.pos - Vec2(0, 9)
        XCTAssertEqual(w.grabBody(at: grip), ball)
        let path = (0...20).map { grip + Vec2(0, -Float($0) * 6) } + (0...40).map { grip + Vec2(Float($0) * 10, -120) }
        for p in path { w.dragGrabbed(to: p, dt: 1.0 / 60); w.step(dt: 1.0 / 60) }
        w.releaseGrabbed(velocity: .zero)
        run(w, seconds: 1.5)
        XCTAssertEqual(stacks(w).count, 1)
        XCTAssertTrue(stacks(w)[0].complete)
    }

    func testBowlingOneBallKnocksDownThreeSnowmen() {
        let w = makeWorld { $0.intensity = 0 }
        for x in [Float(700), 770, 840] { standing(w, [15, 11, 8], at: x, on: -1) }
        let ball = standing(w, [12], at: 300, on: -1)
        XCTAssertEqual(stacks(w).filter { $0.complete }.count, 3)
        _ = w.drainEvents()
        // Bowl it: pick it up and fling it along the ground.
        _ = w.grabBody(at: w.body(id: ball)!.pos - Vec2(0, 12))
        w.releaseGrabbed(velocity: Vec2(950, 0))
        var toppled = 0
        for _ in 0..<(60 * 4) {
            w.step(dt: 1.0 / 60)
            toppled += w.drainEvents().filter { if case .snowmanToppled(_, true) = $0 { return true } else { return false } }.count
        }
        XCTAssertEqual(toppled, 3, "strike!")
        XCTAssertTrue(stacks(w).allSatisfy { $0.balls.count == 1 }, "every snowman came apart")
        XCTAssertEqual(stacks(w).count, 10, "into nine balls, plus the bowling ball")
    }

    func testAWindowFlickedUpwardCatapultsASnowman() {
        let w = makeWorld { $0.intensity = 0 }
        var win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 500, w: 600, h: 200))
        w.updateWindows([win], dt: 1.0 / 30)
        let man = standing(w, [15, 11, 8], at: 600, on: 1)
        run(w, seconds: 0.3, windows: [win])
        _ = w.drainEvents()
        // Flick the window up fast, then stop dead.
        for _ in 0..<4 {
            win.rect.y -= 50
            w.updateWindows([win], dt: 1.0 / 30)
            w.step(dt: 1.0 / 60); w.step(dt: 1.0 / 60)
        }
        var highest: Float = .infinity
        var events: [WorldEvent] = []
        for frame in 0..<(60 * 3) {
            if frame % 2 == 0 { w.updateWindows([win], dt: 1.0 / 30) }
            w.step(dt: 1.0 / 60)
            events += w.drainEvents()
            if let b = w.body(id: man) { highest = min(highest, b.pos.y) }
        }
        XCTAssertLessThan(highest, win.rect.y - 100, "flight: 10/10")
        XCTAssertTrue(events.contains { if case .snowmanToppled(_, true) = $0 { return true } else { return false } },
                      "landing: 0/10")
        XCTAssertFalse(stacks(w).contains { $0.complete })
    }

    func testASnowmanSurvivesAGentleDropButNotAHighOne() {
        let w = makeWorld { $0.intensity = 0 }
        let low = w.addBody(.stack, at: Vec2(400, screen.floorY - 40), balls: [15, 11, 8])
        w.addBody(.stack, at: Vec2(900, 100), balls: [15, 11, 8])
        run(w, seconds: 3)
        XCTAssertTrue(w.body(id: low)?.complete ?? false, "a short hop is fine")
        XCTAssertEqual(stacks(w).filter { $0.complete }.count, 1, "the long fall broke the other one")
    }

    func testABallSitsStillWhileItsWindowIsJerkedOutFromUnderIt() {
        let w = makeWorld { $0.intensity = 0 }
        var win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 500, w: 600, h: 200))
        w.updateWindows([win], dt: 1.0 / 30)
        let ball = standing(w, [10], at: 600, on: 1)
        run(w, seconds: 0.2, windows: [win])
        // Yank the window to the right: the ball rolls, so it is barely dragged along…
        win.rect.x += 150
        run(w, seconds: 0.5, windows: [win])
        XCTAssertEqual(w.body(id: ball)!.pos.x, 600, accuracy: 25)
        // …and keep pulling until the window's left edge has passed under it: it drops.
        for _ in 0..<40 {
            win.rect.x += 10
            w.updateWindows([win], dt: 1.0 / 30)
            w.step(dt: 1.0 / 60); w.step(dt: 1.0 / 60)
        }
        run(w, seconds: 2, windows: [win])
        XCTAssertEqual(w.body(id: ball)?.support, -1, "it fell to the ground")
    }

    func testWhenItsWindowClosesABallFallsOntoTheWindowBelow() {
        let w = makeWorld { $0.intensity = 0 }
        let upper = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 200))
        let lower = TrackedWindow(id: 2, rect: Rect(x: 200, y: 600, w: 800, h: 200))
        w.updateWindows([upper, lower], dt: 1.0 / 30)
        let ball = standing(w, [10], at: 650, on: 1)
        run(w, seconds: 0.05, windows: [lower])
        XCTAssertTrue(w.body(id: ball)!.isAirborne, "it doesn't vanish: it falls")
        run(w, seconds: 2, windows: [lower])
        XCTAssertEqual(w.body(id: ball)?.support, 2, "caught by the window below")
        XCTAssertEqual(w.body(id: ball)!.pos.y, 600, accuracy: 1)
    }

    func testABallBeingRolledFallsWhenItsWindowCloses() {
        let w = makeWorld { $0.intensity = 0 }
        let upper = TrackedWindow(id: 1, rect: Rect(x: 300, y: 300, w: 600, h: 200))
        w.updateWindows([upper], dt: 1.0 / 30)
        let s = surface(w, 1)
        for i in 0..<s.cells.count { s.cells[i] = 12 }
        let y = upper.rect.y - 10
        for k in 0...30 {
            w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(500 + Float(k) * 4, y), rolling: true))
        }
        XCTAssertNotNil(w.rollingBall)
        w.updateWindows([], dt: 1.0 / 30)
        w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(620, y), rolling: true))
        XCTAssertNil(w.rollingBall)
        XCTAssertEqual(stacks(w).count, 1, "the ball didn't vanish")
        for _ in 0..<(60 * 2) { w.step(dt: 1.0 / 60, input: InputState(cursor: Vec2(620, y), rolling: true)) }
        XCTAssertEqual(stacks(w)[0].support, -1)
    }

    func testTheSnowcatLobsSnowmenOverItsCab() {
        let w = makeWorld { $0.intensity = 0 }
        let man = standing(w, [15, 11, 8], at: 700, on: -1)
        w.sendSnowcat()
        _ = runPlough(w)
        run(w, seconds: 2)
        let b = w.body(id: man)
        XCTAssertNotNil(b, "nothing is lost")
        XCTAssertTrue(b?.complete ?? false)
        XCTAssertTrue(b?.isResting ?? false)
    }

    // MARK: Light show on windows

    func testFairyLightsRunAlongVisibleWindowTops() {
        let w = makeWorld { $0.windowLights = .twinkle; $0.intensity = 0 }
        let front = TrackedWindow(id: 1, rect: Rect(x: 200, y: 200, w: 400, h: 400))
        let back = TrackedWindow(id: 2, rect: Rect(x: 400, y: 350, w: 600, h: 300))
        w.updateWindows([front, back], dt: 1.0 / 30)
        var out: [Instance] = []
        w.buildInstances(into: &out)
        let bulbs = out.filter { $0.kind == Prim.circle && $0.size.x == 3.6 }
        XCTAssertGreaterThan(bulbs.count, 40)
        // None hang where the back window's top edge is hidden behind the front one.
        XCTAssertFalse(bulbs.contains { $0.center.x > 400 && $0.center.x < 600 && abs($0.center.y - 352) < 8 })
    }

    func testLightShowFollowsTheMusicAndFallsBackToTwinkle() {
        let w = makeWorld { $0.windowLights = .music; $0.intensity = 0 }
        XCTAssertFalse(w.lightsFollowMusic, "no audio yet: twinkle")
        w.audio = AudioInput(live: true, level: 0.8, beats: 1)
        w.step(dt: 1.0 / 60)
        XCTAssertTrue(w.lightsFollowMusic)
        let onBeat = (0..<30).map { w.windowLightLevel($0, 1) }.reduce(0, +)
        for _ in 0..<60 { w.step(dt: 1.0 / 60) }   // the pulse dies away
        let between = (0..<30).map { w.windowLightLevel($0, 1) }.reduce(0, +)
        XCTAssertGreaterThan(onBeat, between * 1.2, "lights flash on the beat")
        w.audio = AudioInput(live: false)
        w.step(dt: 1.0 / 60)
        XCTAssertFalse(w.lightsFollowMusic, "permission gone: back to twinkling")
        for i in 0..<100 { XCTAssertTrue((0...1).contains(w.windowLightLevel(i, Float(i) * 0.3))) }
    }

    // MARK: Everything at once

    func testEverythingDrawsTogether() {
        let w = makeWorld {
            $0.lightsOn = true; $0.treePlacement = .window; $0.windowLights = .twinkle; $0.campfireOn = true
        }
        let win = TrackedWindow(id: 1, rect: Rect(x: 300, y: 400, w: 800, h: 300), focused: true)
        w.updateWindows([win], dt: 1.0 / 30)
        w.callSanta()
        w.freezeScreen()
        w.sendSnowcat()
        run(w, seconds: 3, windows: [win])
        var out: [Instance] = []
        w.buildInstances(into: &out)
        XCTAssertGreaterThan(out.count, 500)
        XCTAssertFalse(w.isIdle)
        for i in out { XCTAssertTrue(i.size.x.isFinite && i.size.y.isFinite && i.center.x.isFinite) }
    }

    func testInstanceLayoutMatchesShader() {
        XCTAssertEqual(MemoryLayout<Instance>.stride, 48)
        XCTAssertEqual(MemoryLayout<Instance>.offset(of: \Instance.color), 16)
        XCTAssertEqual(MemoryLayout<Instance>.offset(of: \Instance.kind), 32)
        XCTAssertEqual(MemoryLayout<Instance>.offset(of: \Instance.extra), 40)
    }
}
