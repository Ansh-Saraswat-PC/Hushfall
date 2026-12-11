import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private let wallpapers = WallpaperManager()
    private var engine: SnowEngine?
    private var window: MainWindowController?
    private var statusMenu: MenuController?
    private var watch: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let engine = SnowEngine(settings: settings) else {
            let alert = NSAlert()
            alert.messageText = "\(AppInfo.name) needs Metal"
            alert.informativeText = "This Mac's graphics could not be set up for drawing snow."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        self.engine = engine
        window = MainWindowController(settings: settings, engine: engine, wallpapers: wallpapers)
        buildMainMenu()
        engine.start()
        updateStatusItem()
        // Settings changed (from the window or the menu): keep the menu bar icon in step.
        watch = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatusItem() }
        }
        if settings.showWindowAtLaunch { window?.show() }
    }

    /// Clicking the Dock icon brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    /// Closing the window doesn't stop the snow.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func showWindow() { window?.show() }

    private func updateStatusItem() {
        guard let engine else { return }
        if settings.showMenuBarIcon, statusMenu == nil {
            statusMenu = MenuController(settings: settings, engine: engine) { [weak self] in self?.showWindow() }
        } else if !settings.showMenuBarIcon, let m = statusMenu {
            m.remove()
            statusMenu = nil
        }
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let name = AppInfo.name

        let appItem = NSMenuItem()
        let app = NSMenu(title: name)
        app.addItem(withTitle: "About \(name)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showWindow), keyEquivalent: ",")
        settingsItem.target = self
        app.addItem(settingsItem)
        app.addItem(.separator())
        app.addItem(withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = app.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app
        main.addItem(appItem)

        let windowItem = NSMenuItem()
        let win = NSMenu(title: "Window")
        win.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(.separator())
        let open = NSMenuItem(title: name, action: #selector(showWindow), keyEquivalent: "0")
        open.target = self
        win.addItem(open)
        windowItem.submenu = win
        main.addItem(windowItem)
        NSApp.windowsMenu = win

        NSApp.mainMenu = main
    }
}

@main
enum HushfallApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)     // a proper app: Dock icon, menus and a window
        withExtendedLifetime(delegate) { app.run() }
    }
}
