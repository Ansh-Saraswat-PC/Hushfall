import Combine
import Foundation
import SnowCore

/// User preferences, persisted in UserDefaults. Observable, so the app's
/// window updates whenever anything changes (from the window or the menu).
@MainActor
final class Settings: ObservableObject {
    private let d = UserDefaults.standard
    var onChange: (() -> Void)?

    init() {
        d.register(defaults: [
            Key.snowing: true,
            Key.intensity: 1.0,
            Key.windiness: 0.4,
            Key.onWindows: true,
            Key.onFloor: true,
            Key.warmMelt: true,
            Key.cursor: true,
            Key.behind: false,
            Key.lightsOn: true,
            Key.lightPattern: LightPattern.twinkle.rawValue,
            Key.lightPalette: LightPalette.classic.rawValue,
            Key.tree: TreePlacement.window.rawValue,
            Key.autoPlough: true,
            Key.windowLights: WindowLightMode.off.rawValue,
            Key.campfire: false,
            Key.campfireSound: true,
            Key.santaVisits: true,
            Key.menuBarIcon: false,
            Key.idleFreezeMinutes: 5,
            Key.idleThaw: true,
            Key.windowAtLaunch: true,
        ])
    }

    private enum Key {
        static let snowing = "snowing"
        static let intensity = "intensity"
        static let windiness = "windiness"
        static let onWindows = "accumulateOnWindows"
        static let onFloor = "accumulateOnFloor"
        static let warmMelt = "warmWindowsMelt"
        static let cursor = "cursorInteraction"
        static let behind = "drawBehindWindows"
        static let lightsOn = "lightsOn"
        static let lightPattern = "lightPattern"
        static let lightPalette = "lightPalette"
        static let tree = "treePlacement"
        static let autoPlough = "autoPlough"
        static let windowLights = "windowLights"
        static let campfire = "campfireOn"
        static let campfireSound = "campfireSound"
        static let santaVisits = "santaVisits"
        static let menuBarIcon = "showMenuBarIcon"
        static let idleFreezeMinutes = "idleFreezeMinutes"
        static let idleThaw = "idleThawOnReturn"
        static let windowAtLaunch = "showWindowAtLaunch"
    }

    private func bool(_ k: String) -> Bool { d.bool(forKey: k) }
    private func store(_ v: Any, _ k: String) {
        objectWillChange.send()
        d.set(v, forKey: k)
        onChange?()
    }

    var snowing: Bool { get { bool(Key.snowing) } set { store(newValue, Key.snowing) } }
    var intensity: Double { get { d.double(forKey: Key.intensity) } set { store(newValue, Key.intensity) } }
    var windiness: Double { get { d.double(forKey: Key.windiness) } set { store(newValue, Key.windiness) } }
    var accumulateOnWindows: Bool { get { bool(Key.onWindows) } set { store(newValue, Key.onWindows) } }
    var accumulateOnFloor: Bool { get { bool(Key.onFloor) } set { store(newValue, Key.onFloor) } }
    var warmWindowsMelt: Bool { get { bool(Key.warmMelt) } set { store(newValue, Key.warmMelt) } }
    var cursorInteraction: Bool { get { bool(Key.cursor) } set { store(newValue, Key.cursor) } }
    var drawBehindWindows: Bool { get { bool(Key.behind) } set { store(newValue, Key.behind) } }
    var lightsOn: Bool { get { bool(Key.lightsOn) } set { store(newValue, Key.lightsOn) } }
    var autoPlough: Bool { get { bool(Key.autoPlough) } set { store(newValue, Key.autoPlough) } }
    var lightPattern: LightPattern {
        get { LightPattern(rawValue: d.integer(forKey: Key.lightPattern)) ?? .twinkle }
        set { store(newValue.rawValue, Key.lightPattern) }
    }
    var lightPalette: LightPalette {
        get { LightPalette(rawValue: d.integer(forKey: Key.lightPalette)) ?? .classic }
        set { store(newValue.rawValue, Key.lightPalette) }
    }
    var windowLights: WindowLightMode {
        get { WindowLightMode(rawValue: d.integer(forKey: Key.windowLights)) ?? .off }
        set { store(newValue.rawValue, Key.windowLights) }
    }
    var campfireOn: Bool { get { bool(Key.campfire) } set { store(newValue, Key.campfire) } }
    var campfireSound: Bool { get { bool(Key.campfireSound) } set { store(newValue, Key.campfireSound) } }
    var santaVisits: Bool { get { bool(Key.santaVisits) } set { store(newValue, Key.santaVisits) } }
    /// Freeze the screen after this many idle minutes (0 = never).
    var idleFreezeMinutes: Int {
        get { d.integer(forKey: Key.idleFreezeMinutes) }
        set { store(newValue, Key.idleFreezeMinutes) }
    }
    var idleThawOnReturn: Bool { get { bool(Key.idleThaw) } set { store(newValue, Key.idleThaw) } }
    static let idleChoices: [(String, Int)] = [("Never", 0), ("2 min", 2), ("5 min", 5), ("10 min", 10), ("15 min", 15)]
    var showMenuBarIcon: Bool { get { bool(Key.menuBarIcon) } set { store(newValue, Key.menuBarIcon) } }
    var showWindowAtLaunch: Bool { get { bool(Key.windowAtLaunch) } set { store(newValue, Key.windowAtLaunch) } }
    var treePlacement: TreePlacement {
        get { TreePlacement(rawValue: d.integer(forKey: Key.tree)) ?? .window }
        set { store(newValue.rawValue, Key.tree) }
    }

    func makeConfig(lowPower: Bool, reduceMotion: Bool) -> SnowConfig {
        var c = SnowConfig()
        c.snowing = snowing
        c.intensity = Float(intensity) * (lowPower ? 0.5 : 1)
        c.windiness = Float(windiness)
        c.accumulateOnWindows = accumulateOnWindows
        c.accumulateOnFloor = accumulateOnFloor
        c.warmWindowsMelt = warmWindowsMelt
        c.cursorInteraction = cursorInteraction
        c.reducedMotion = reduceMotion
        c.lightsOn = lightsOn
        c.lightPattern = lightPattern
        c.lightPalette = lightPalette
        c.treePlacement = treePlacement
        c.autoPlough = autoPlough
        c.windowLights = windowLights
        c.campfireOn = campfireOn
        c.santaVisits = santaVisits
        return c
    }

    static let intensities: [(String, Double)] = [
        ("Flurries", 0.4), ("Steady", 1.0), ("Heavy", 2.0), ("Blizzard", 3.5),
    ]
    static let winds: [(String, Double)] = [
        ("Still", 0.0), ("Breezy", 0.4), ("Gusty", 0.75), ("Gale", 1.0),
    ]
}
