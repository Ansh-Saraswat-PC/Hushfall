import AppKit
import ServiceManagement
import SnowCore

/// NSMenuItem that runs a closure.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, on: Bool = false, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        state = on ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}

/// The optional snowflake in the menu bar: quick access to everything without
/// opening the app's window.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private let settings: Settings
    private let engine: SnowEngine
    private let openWindow: () -> Void
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    init(settings: Settings, engine: SnowEngine, openWindow: @escaping () -> Void) {
        self.settings = settings
        self.engine = engine
        self.openWindow = openWindow
        super.init()
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: AppInfo.name)
            image?.isTemplate = true
            button.image = image
        }
        menu.delegate = self
        statusItem.menu = menu
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = settings
        menu.addItem(ActionItem("Open \(AppInfo.name)…") { [openWindow] in openWindow() })
        menu.addItem(.separator())

        menu.addItem(ActionItem("Let It Snow", on: s.snowing) { s.snowing.toggle() })
        menu.autoenablesItems = false
        menu.addItem(submenu("Snowfall", Settings.intensities, current: s.intensity) { s.intensity = $0 })
        menu.addItem(submenu("Wind", Settings.winds, current: s.windiness) { s.windiness = $0 })

        menu.addItem(.separator())
        menu.addItem(ActionItem("Settle on Windows", on: s.accumulateOnWindows) { s.accumulateOnWindows.toggle() })
        menu.addItem(ActionItem("Pile Up Along the Dock", on: s.accumulateOnFloor) { s.accumulateOnFloor.toggle() })
        menu.addItem(ActionItem("Active Window Melts Snow", on: s.warmWindowsMelt) { s.warmWindowsMelt.toggle() })
        menu.addItem(ActionItem("Cursor Stirs Snow  (hold ⌥ to roll a snowball)", on: s.cursorInteraction) {
            s.cursorInteraction.toggle()
        })
        menu.addItem(ActionItem("Draw Behind Windows", on: s.drawBehindWindows) { s.drawBehindWindows.toggle() })

        // The toys.
        menu.addItem(.separator())
        menu.addItem(ActionItem(engine.isFrozen ? "Thaw the Screen" : "Freeze the Screen") { [engine] in
            engine.toggleFrost()
        })
        let bury = ActionItem("Bury My Desktop in Snow") { [engine] in engine.buryDesktop() }
        bury.isEnabled = !engine.isPloughing
        menu.addItem(bury)
        let santa = ActionItem(engine.santaFlying ? "Santa Is on His Way…" : "Call Santa") { [engine] in
            engine.callSanta()
        }
        santa.isEnabled = !engine.santaFlying
        menu.addItem(santa)
        menu.addItem(ActionItem("Light the Campfire", on: s.campfireOn) { s.campfireOn.toggle() })
        let sound = ActionItem("Crackling Sound", on: s.campfireSound) { s.campfireSound.toggle() }
        sound.indentationLevel = 1
        sound.isEnabled = s.campfireOn
        menu.addItem(sound)
        menu.addItem(lightShowMenu())
        let cat = ActionItem(engine.isPloughing ? "Snowplough Is Out…" : "Send in the Snowplough") { [engine] in
            engine.sendSnowcat()
        }
        cat.isEnabled = !engine.isPloughing
        menu.addItem(cat)
        let tops = ActionItem("Plough the Window Tops") { [engine] in engine.ploughWindows() }
        tops.isEnabled = !engine.isPloughing
        menu.addItem(tops)
        let idle = NSMenuItem(title: "Freeze When Idle", action: nil, keyEquivalent: "")
        let idleMenu = NSMenu(title: "Freeze When Idle")
        for (name, minutes) in Settings.idleChoices {
            idleMenu.addItem(ActionItem(name, on: s.idleFreezeMinutes == minutes) { s.idleFreezeMinutes = minutes })
        }
        idleMenu.addItem(.separator())
        idleMenu.addItem(ActionItem("Thaw When I'm Back", on: s.idleThawOnReturn) { s.idleThawOnReturn.toggle() })
        idle.submenu = idleMenu
        menu.addItem(idle)

        menu.addItem(.separator())
        menu.addItem(lightsMenu())
        menu.addItem(treeMenu())
        menu.addItem(ActionItem("Snowplough When the Ground Gets Deep", on: s.autoPlough) { s.autoPlough.toggle() })
        menu.addItem(ActionItem("Santa Visits Now and Then", on: s.santaVisits) { s.santaVisits.toggle() })

        menu.addItem(.separator())
        menu.addItem(ActionItem("Shake Snow Off All Windows") { [engine] in engine.shakeOffAllWindows() })
        menu.addItem(ActionItem("Clear the Ground") { [engine] in engine.clearGround() })

        menu.addItem(.separator())
        let loginOn = SMAppService.mainApp.status == .enabled
        menu.addItem(ActionItem("Open at Login", on: loginOn) {
            do {
                if loginOn { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            } catch {
                NSLog("Hushfall: login item change failed: \(error)")
            }
        })
        menu.addItem(ActionItem("About \(AppInfo.name)") {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(options: [
                .credits: NSAttributedString(string: "Free and open source (MIT). Snow physics for your desktop."),
            ])
        })
        menu.addItem(ActionItem("Quit \(AppInfo.name)", key: "q") { NSApp.terminate(nil) })
    }

    private func lightsMenu() -> NSMenuItem {
        let s = settings
        let item = NSMenuItem(title: "Festive Lights", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Festive Lights")
        sub.addItem(ActionItem("Lights On", on: s.lightsOn) { s.lightsOn.toggle() })
        sub.addItem(.separator())
        let patterns: [(String, LightPattern)] = [
            ("Steady", .steady), ("Twinkle", .twinkle), ("Chase", .chase), ("Breathe", .breathe), ("Party", .party),
        ]
        for (name, p) in patterns {
            sub.addItem(ActionItem(name, on: s.lightPattern == p) { s.lightPattern = p; s.lightsOn = true })
        }
        sub.addItem(.separator())
        let palettes: [(String, LightPalette)] = [
            ("Classic Colours", .classic), ("Warm White", .warmWhite), ("Icy Blue", .icy),
        ]
        for (name, p) in palettes {
            sub.addItem(ActionItem(name, on: s.lightPalette == p) { s.lightPalette = p; s.lightsOn = true })
        }
        item.submenu = sub
        return item
    }

    private func treeMenu() -> NSMenuItem {
        let s = settings
        let item = NSMenuItem(title: "Christmas Tree", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Christmas Tree")
        let places: [(String, TreePlacement)] = [
            ("No Tree", .off), ("On the Front Window", .window), ("On the Ground", .ground),
        ]
        for (name, p) in places {
            sub.addItem(ActionItem(name, on: s.treePlacement == p) { s.treePlacement = p })
        }
        sub.addItem(.separator())
        sub.addItem(ActionItem("Move Tree to Front Window") { [engine] in
            s.treePlacement = .window
            engine.moveTreeToFrontWindow()
        })
        item.submenu = sub
        return item
    }

    private func lightShowMenu() -> NSMenuItem {
        let s = settings
        let item = NSMenuItem(title: "Christmas Light Show", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Christmas Light Show")
        sub.autoenablesItems = false
        let modes: [(String, WindowLightMode)] = [
            ("Off", .off), ("Gentle Twinkle", .twinkle), ("Pulse to Music", .music),
        ]
        for (name, m) in modes {
            sub.addItem(ActionItem(name, on: s.windowLights == m) { s.windowLights = m })
        }
        if s.windowLights == .music {
            sub.addItem(.separator())
            let note: String
            switch engine.musicStatus {
            case .listening: note = "Listening to your Mac's audio"
            case .starting: note = "Asking for permission…"
            case .unavailable: note = "No audio access, so twinkling instead"
            case .off: note = "Not listening"
            }
            let info = NSMenuItem(title: note, action: nil, keyEquivalent: "")
            info.isEnabled = false
            sub.addItem(info)
            if engine.musicStatus == .unavailable {
                sub.addItem(ActionItem("Open Screen Recording Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                })
            }
        }
        item.submenu = sub
        return item
    }

    private func submenu(_ title: String, _ options: [(String, Double)], current: Double,
                         set: @escaping (Double) -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu(title: title)
        for (name, value) in options {
            sub.addItem(ActionItem(name, on: abs(value - current) < 0.01) { set(value) })
        }
        item.submenu = sub
        return item
    }
}
