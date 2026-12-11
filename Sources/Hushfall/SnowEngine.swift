import AppKit
import Combine
import QuartzCore
import SnowCore

/// What the window shows about the toys right now.
struct EngineStatus: Equatable {
    var frozen = false
    var santaFlying = false
    var ploughing = false
    var music: AudioMeter.Status = .off
}

/// A borderless panel that never activates the app when clicked, so clicking a
/// present doesn't steal focus from the window you were using.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// One transparent overlay per display. Click-through, except exactly where
/// there is something to click: a present, or frost to scrape.
@MainActor
final class Overlay {
    let window: OverlayPanel
    let view: MetalOverlayView
    let renderer: Renderer
    private(set) var rect: Rect
    private var capturing = false

    init(screen: NSScreen, gpu: GPU, behind: Bool) {
        rect = ScreenGeometry.globalRect(screen.frame)

        let win = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        win.setFrame(screen.frame, display: false)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.isReleasedWhenClosed = false
        win.hidesOnDeactivate = false          // panels hide when the app is inactive by default
        win.becomesKeyOnlyIfNeeded = true
        win.acceptsMouseMovedEvents = false
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let v = MetalOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.metalLayer.device = gpu.device
        win.contentView = v

        window = win
        view = v
        renderer = Renderer(gpu: gpu)

        setBehind(behind)
        window.orderFrontRegardless()
        view.updateDrawableSize()
    }

    func setBehind(_ behind: Bool) {
        // Behind: just above the desktop icons, so flakes pass behind windows
        // while drifts (which sit above window tops) stay visible.
        window.level = behind
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            : .floating
    }

    /// Take clicks only while the pointer is over something interactive.
    func setCapturesMouse(_ on: Bool) {
        guard on != capturing else { return }
        capturing = on
        window.ignoresMouseEvents = !on
    }

    func contains(_ p: Vec2) -> Bool { rect.contains(p) }

    func render(_ instances: [Instance], frost: FrostLayer?) {
        renderer.draw(instances, into: view.metalLayer, screen: rect, frost: frost)
    }

    func close() { window.orderOut(nil); window.close() }
}

/// Owns the simulation, the overlays and the frame loop.
@MainActor
final class SnowEngine: NSObject, ObservableObject {
    /// Refreshed a few times a second for the app's window.
    @Published private(set) var status = EngineStatus()
    private var statusTimer: Float = 0
    private var idleFreeze = IdleFreeze()
    private var idleTimer: Timer?
    let settings: Settings
    let world = World()

    private let gpu: GPU
    private let tracker = WindowTracker()
    private let audioFX = AudioFX()
    private let meter = AudioMeter()
    private let popup = GiftPopup()
    private var overlays: [Overlay] = []
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var windowPollAccum: Float = 0
    private var instances: [Instance] = []
    private var lastMouse: Vec2?
    private var mouseVelocity = Vec2.zero
    private var displaysAsleep = false
    private var idle = false
    private var dragging = false
    /// Where and when the current press started (to tell a click from a drag).
    private var pressStart: (point: Vec2, time: CFTimeInterval)?

    init?(settings: Settings) {
        guard let gpu = GPU() else { return nil }
        self.gpu = gpu
        self.settings = settings
        super.init()
        instances.reserveCapacity(20_000)
    }

    func start() {
        rebuildOverlays()
        applySettings()
        settings.onChange = { [weak self] in self?.applySettings() }

        // Once a second: has anyone touched the Mac lately? (No permission needed.)
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIdle() }
        }
        RunLoop.main.add(t, forMode: .common)
        idleTimer = t

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(screensChanged),
                       name: NSApplication.didChangeScreenParametersNotification, object: nil)
        nc.addObserver(self, selector: #selector(powerChanged),
                       name: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil)

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(displaysSlept),
                       name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(displaysWoke),
                       name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(displaysSlept),
                       name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(displaysWoke),
                       name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(powerChanged),
                       name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    // MARK: Actions from the menu

    func shakeOffAllWindows() { world.shakeOffAllWindows(); wake() }
    func clearGround() { world.clearFloor(); wake() }
    func sendSnowcat() { world.sendSnowcat(); wake() }
    func ploughWindows() { world.ploughWindows(); wake() }
    func buryDesktop() { world.buryDesktop(); wake() }
    func callSanta() { world.callSanta(); wake() }
    func moveTreeToFrontWindow() { world.moveTreeToFrontWindow(); wake() }
    func toggleFrost() {
        if world.frostState == .freezing { world.thawScreen() } else { world.freezeScreen() }
        status.frozen = world.frostState == .freezing
        wake()
    }
    var isPloughing: Bool { world.isPloughing }
    var isFrozen: Bool { world.frostState == .freezing }
    var santaFlying: Bool { world.santa != nil }
    var musicStatus: AudioMeter.Status { meter.status }

    // MARK: Settings & power

    private var lowPower: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }

    func applySettings() {
        let wasOnWindows = world.config.accumulateOnWindows
        world.config = settings.makeConfig(
            lowPower: lowPower,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        world.maxParticles = lowPower ? 1500 : 4000
        if wasOnWindows && !world.config.accumulateOnWindows { world.shakeOffAllWindows() }
        overlays.forEach { $0.setBehind(settings.drawBehindWindows) }
        idleFreeze.minutes = settings.idleFreezeMinutes
        idleFreeze.thawOnReturn = settings.idleThawOnReturn
        audioFX.setCrackle(settings.campfireOn && settings.campfireSound)
        if settings.windowLights == .music { meter.start() } else { meter.stop() }
        updateFrameRate()
        wake()
    }

    private func updateFrameRate() {
        guard let link else { return }
        if lowPower {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        } else {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        }
    }

    @objc nonisolated private func powerChanged() {
        // Power-state notifications can arrive on a background thread.
        Task { @MainActor [weak self] in self?.applySettings() }
    }

    @objc private func displaysSlept() {
        displaysAsleep = true
        link?.isPaused = true
        audioFX.setCrackle(false)
    }

    @objc private func displaysWoke() {
        displaysAsleep = false
        lastTimestamp = 0
        audioFX.setCrackle(settings.campfireOn && settings.campfireSound)
        wake()
    }

    private func wake() {
        idle = false
        if !displaysAsleep { link?.isPaused = false }
    }

    // MARK: Idle freeze

    /// Frost creeps over the screen after a while with nobody at the Mac, and
    /// melts away when they come back.
    private func checkIdle() {
        guard !displaysAsleep, let anyInput = CGEventType(rawValue: ~0) else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        switch idleFreeze.update(idleSeconds: idle, frozen: world.frostState == .freezing) {
        case .freeze:
            world.freezeScreen()
            wake()
        case .thaw:
            world.thawScreen()
            wake()
        case .none:
            break
        }
    }

    // MARK: Overlays

    @objc private func screensChanged() {
        rebuildOverlays()
    }

    private func rebuildOverlays() {
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { Overlay(screen: $0, gpu: gpu, behind: settings.drawBehindWindows) }
        for o in overlays {
            o.view.onMouseDown = { [weak self] clicks in self?.overlayClicked(clicks: clicks) }
            o.view.onMouseUp = { [weak self] in self?.overlayReleased() }
        }
        world.setScreens(NSScreen.screens.map(ScreenGeometry.info(for:)))

        link?.invalidate()
        if let first = overlays.first {
            let l = first.view.displayLink(target: self, selector: #selector(tick(_:)))
            l.add(to: .main, forMode: .common)
            link = l
            lastTimestamp = 0
            updateFrameRate()
        }
    }

    // MARK: Clicks

    /// Press on the tree, a snowman, a ball or a present to pick it up.
    /// A double-click on frost (anywhere else) thaws it.
    private func overlayClicked(clicks: Int) {
        let p = ScreenGeometry.globalPoint(NSEvent.mouseLocation)
        if world.grabBody(at: p) != nil {
            pressStart = (p, CACurrentMediaTime())
            wake()
            return
        }
        if world.frostActive && clicks >= 2 {
            world.thawScreen()
        }
    }

    /// Let go: a quick click on a present opens it; anything else is thrown
    /// with the pointer's speed.
    private func overlayReleased() {
        guard let id = world.grabbedID else { return }
        let p = ScreenGeometry.globalPoint(NSEvent.mouseLocation)
        let wasClick = pressStart.map { (p - $0.point).length < 5 && CACurrentMediaTime() - $0.time < 0.35 } ?? false
        pressStart = nil
        if wasClick, world.body(id: id)?.kind == .present {
            world.releaseGrabbed(velocity: .zero)
            world.openPresent(id: id)
        } else {
            world.releaseGrabbed(velocity: mouseVelocity)
        }
    }

    /// Clicks pass straight through to your apps, except over something you
    /// can pick up (the tree, a snowman, a ball, a present) or over frost (so
    /// you can scrape it without clicking what's under it).
    private func updateMouseCapture(_ p: Vec2) {
        let buttonDown = NSEvent.pressedMouseButtons & 1 != 0
        if !buttonDown {
            dragging = false
            // Missed the button coming up (it happened outside us): let go anyway.
            if world.grabbedID != nil { overlayReleased() }
        }
        let overBody = world.body(at: p) != nil
        let overIce = world.frostState == .freezing && world.frost(at: p) > 0.3
        if buttonDown && (overIce || overBody) { dragging = true }
        let holding = world.grabbedID != nil
        let capture = overBody || overIce || holding || (dragging && world.frostActive)
        for o in overlays { o.setCapturesMouse(capture && (o.contains(p) || holding)) }
    }

    // MARK: Frame loop

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt: Float = lastTimestamp == 0 ? 1.0 / 60 : Float(now - lastTimestamp)
        lastTimestamp = now

        // Window positions at ~30 Hz is plenty, and keeps CPU low.
        windowPollAccum += dt
        if windowPollAccum >= 1.0 / 30 {
            world.updateWindows(tracker.snapshot(), dt: windowPollAccum)
            windowPollAccum = 0
        }

        let input = readInput(dt)
        if let p = input.cursor, world.grabbedID != nil {
            world.dragGrabbed(to: p, dt: dt)
        }
        if let p = input.cursor {
            if world.frostActive, let last = previousMouse {
                let held = NSEvent.pressedMouseButtons & 1 != 0
                // Moving the pointer scrapes a narrow line; dragging scrapes a wide one.
                if (p - last).length > 0.5 { world.scrapeFrost(from: last, to: p, radius: held ? 28 : 11) }
            }
            updateMouseCapture(p)
        }
        world.audio = meter.snapshot()
        world.step(dt: dt, input: input)
        handleEvents()
        statusTimer -= dt
        if statusTimer <= 0 {
            statusTimer = 0.25
            let now = EngineStatus(frozen: isFrozen, santaFlying: santaFlying, ploughing: isPloughing,
                                   music: meter.status)
            if now != status { status = now }
        }

        world.buildInstances(into: &instances)
        for (i, o) in overlays.enumerated() {
            let frost = world.frostActive && i < world.frost.count ? world.frost[i] : nil
            o.render(instances, frost: frost)
        }

        // Nothing falling, settled or lit: stop drawing entirely until needed.
        if !world.config.snowing && world.isIdle {
            if idle { link.isPaused = true } else { idle = true }   // one more frame to clear
        }
    }

    private func handleEvents() {
        for e in world.drainEvents() {
            switch e {
            case .snowmanBuilt:
                audioFX.chime(.snowman)
            case .presentOpened(_, let at):
                audioFX.chime(.gift)
                popup.show(near: ScreenGeometry.cocoaPoint(at))
            case .presentLanded, .santaArrived, .frostCleared, .snowmanToppled:
                break
            }
        }
    }

    private var previousMouse: Vec2?

    private func readInput(_ dt: Float) -> InputState {
        let p = ScreenGeometry.globalPoint(NSEvent.mouseLocation)
        previousMouse = lastMouse
        if let last = lastMouse {
            let instant = (p - last) * (1 / max(dt, 1.0 / 240))
            mouseVelocity = mouseVelocity + (instant - mouseVelocity) * 0.5
        }
        lastMouse = p
        let rolling = NSEvent.modifierFlags.contains(.option)
        return InputState(cursor: p, cursorVelocity: mouseVelocity, rolling: rolling)
    }
}
