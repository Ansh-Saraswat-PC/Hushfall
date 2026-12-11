import AppKit
import Combine

/// The winter wallpapers that ship with the app, and setting or restoring the
/// desktop picture.
@MainActor
final class WallpaperManager: ObservableObject {
    struct Wallpaper: Identifiable, Hashable {
        let id: String            // file stem, e.g. "aurora-lake"
        let title: String
        let url: URL
        let thumbnailURL: URL
    }

    @Published private(set) var wallpapers: [Wallpaper] = []
    /// The one currently on the main display, if it is one of ours.
    @Published private(set) var current: String?
    @Published private(set) var canRestore = false

    private let defaults = UserDefaults.standard
    private let savedKey = "previousWallpapers"

    init() {
        load()
        refresh()
    }

    /// Bundled in Contents/Resources/Wallpapers; when running from the source
    /// tree (swift run) they're read from Resources/Wallpapers in the repo.
    private var sourceFolder: URL? {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Wallpapers"),
           FileManager.default.fileExists(atPath: url.path) { return url }
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Wallpapers")
        return FileManager.default.fileExists(atPath: repo.path) ? repo : nil
    }

    /// Where applied wallpapers are copied, so they keep working even if the
    /// app is moved or deleted.
    private var libraryFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(AppInfo.name, isDirectory: true)
            .appendingPathComponent("Wallpapers", isDirectory: true)
    }

    private func load() {
        guard let folder = sourceFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return }
        let order = ["moonlit-pines", "aurora-lake", "cabin-glow", "alpine-dawn", "quiet-snowfall", "blue-ridges"]
        wallpapers = files
            .filter { $0.pathExtension == "jpg" && !$0.lastPathComponent.hasSuffix("-thumb.jpg") }
            .map { url in
                let stem = url.deletingPathExtension().lastPathComponent
                let title = stem.split(separator: "-").map { $0.capitalized }.joined(separator: " ")
                return Wallpaper(id: stem, title: title, url: url,
                                 thumbnailURL: folder.appendingPathComponent(stem + "-thumb.jpg"))
            }
            .sorted { (order.firstIndex(of: $0.id) ?? 99, $0.id) < (order.firstIndex(of: $1.id) ?? 99, $1.id) }
    }

    func refresh() {
        let main = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        current = wallpapers.first { $0.url.lastPathComponent == main?.lastPathComponent }?.id
        canRestore = defaults.dictionary(forKey: savedKey) != nil
    }

    func thumbnail(_ w: Wallpaper) -> NSImage? {
        NSImage(contentsOf: w.thumbnailURL) ?? NSImage(contentsOf: w.url)
    }

    /// Put a wallpaper on every display. The first time, remember what was
    /// there before so it can be put back.
    func apply(_ w: Wallpaper) {
        do {
            try FileManager.default.createDirectory(at: libraryFolder, withIntermediateDirectories: true)
            let dest = libraryFolder.appendingPathComponent(w.url.lastPathComponent)
            if !FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.copyItem(at: w.url, to: dest)
            }
            rememberCurrentWallpapers()
            let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
                .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                .allowClipping: true,
            ]
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(dest, for: screen, options: options)
            }
        } catch {
            NSLog("\(AppInfo.name): couldn't set wallpaper: \(error.localizedDescription)")
        }
        refresh()
    }

    /// Put back the wallpapers that were there before the first one of ours.
    func restore() {
        guard let saved = defaults.dictionary(forKey: savedKey) as? [String: String] else { return }
        for screen in NSScreen.screens {
            let key = screenKey(screen)
            guard let path = saved[key] ?? saved.values.first else { continue }
            try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: path), for: screen, options: [:])
        }
        defaults.removeObject(forKey: savedKey)
        refresh()
    }

    private func rememberCurrentWallpapers() {
        guard defaults.dictionary(forKey: savedKey) == nil else { return }   // keep the very first
        var saved: [String: String] = [:]
        for screen in NSScreen.screens {
            if let url = NSWorkspace.shared.desktopImageURL(for: screen),
               !url.path.hasPrefix(libraryFolder.path) {
                saved[screenKey(screen)] = url.path
            }
        }
        if !saved.isEmpty { defaults.set(saved, forKey: savedKey) }
    }

    private func screenKey(_ screen: NSScreen) -> String {
        let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return n.map { "display-\($0.uint32Value)" } ?? screen.localizedName
    }
}
