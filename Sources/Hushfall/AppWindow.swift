import AppKit
import ServiceManagement
import SnowCore
import SwiftUI

// MARK: - Window

/// The app's main window. Closing it leaves the snow running; click the Dock
/// icon (or the menu bar snowflake) to bring it back.
@MainActor
final class MainWindowController {
    let window: NSWindow

    init(settings: Settings, engine: SnowEngine, wallpapers: WallpaperManager) {
        let root = ContentView()
            .environmentObject(settings)
            .environmentObject(engine)
            .environmentObject(wallpapers)
        let host = NSHostingController(rootView: root)
        window = NSWindow(contentViewController: host)
        window.title = AppInfo.name
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 920, height: 640))
        window.minSize = NSSize(width: 760, height: 520)
        window.center()
        window.setFrameAutosaveName("MainWindow")
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Layout

enum Page: String, CaseIterable, Identifiable {
    case snow, toys, decorations, wallpapers, general
    var id: String { rawValue }

    var title: String {
        switch self {
        case .snow: return "Snow"
        case .toys: return "Toys"
        case .decorations: return "Decorations"
        case .wallpapers: return "Wallpapers"
        case .general: return "General"
        }
    }

    var icon: String {
        switch self {
        case .snow: return "snowflake"
        case .toys: return "sparkles"
        case .decorations: return "tree"
        case .wallpapers: return "photo.on.rectangle"
        case .general: return "gearshape"
        }
    }
}

struct ContentView: View {
    @State private var page: Page? = .snow
    @EnvironmentObject var settings: Settings

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .safeAreaInset(edge: .bottom) { SnowingSwitch().padding(12) }
        } detail: {
            Group {
                switch page ?? .snow {
                case .snow: SnowPage()
                case .toys: ToysPage()
                case .decorations: DecorationsPage()
                case .wallpapers: WallpapersPage()
                case .general: GeneralPage()
                }
            }
            .navigationTitle((page ?? .snow).title)
        }
    }
}

/// The big on/off switch at the bottom of the sidebar.
struct SnowingSwitch: View {
    @EnvironmentObject var settings: Settings

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: settings.snowing ? "cloud.snow.fill" : "cloud")
                .font(.title2)
                .foregroundStyle(settings.snowing ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(settings.snowing ? "Snowing" : "Paused").font(.headline)
                Text(settings.snowing ? "Snow is falling" : "Snow is thawing").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $settings.snowing).toggleStyle(.switch).labelsHidden()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.6)))
    }
}

// MARK: - Snow

struct SnowPage: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var engine: SnowEngine

    var body: some View {
        Form {
            Section {
                Picker("Snowfall", selection: $settings.intensity) {
                    ForEach(Settings.intensities.indices, id: \.self) { i in
                        Text(Settings.intensities[i].0).tag(Settings.intensities[i].1)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Wind", selection: $settings.windiness) {
                    ForEach(Settings.winds.indices, id: \.self) { i in
                        Text(Settings.winds[i].0).tag(Settings.winds[i].1)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Weather")
            }
            Section {
                Toggle("Settle on windows", isOn: $settings.accumulateOnWindows)
                Toggle("Pile up along the Dock", isOn: $settings.accumulateOnFloor)
                Toggle("The window you're using melts its snow", isOn: $settings.warmWindowsMelt)
                Toggle("Snow swirls around the pointer", isOn: $settings.cursorInteraction)
                Toggle("Fall behind windows instead of in front", isOn: $settings.drawBehindWindows)
            } header: {
                Text("Snow")
            } footer: {
                Text("Drifts are kept to a natural depth: about 20 pt on window tops and 24 pt along the Dock. Shake a window and its snow flies off.")
            }
            Section {
                HStack {
                    Button("Shake Snow Off All Windows") { engine.shakeOffAllWindows() }
                    Button("Clear the Ground") { engine.clearGround() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Toys

struct ToyCard<Controls: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    @ViewBuilder let controls: Controls

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(tint.gradient)
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint.opacity(0.14)))
            Text(title).font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            controls
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(.background))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary))
        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
    }
}

struct ToysPage: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var engine: SnowEngine

    private let columns = [GridItem(.adaptive(minimum: 230), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ToyCard(icon: "gift.fill", tint: .red, title: "Call Santa",
                        detail: "Santa and his elves fly in, build a snowman on one of your windows, and leave a present. Click it to open.") {
                    Button(engine.status.santaFlying ? "Santa Is on His Way…" : "Call Santa") { engine.callSanta() }
                        .buttonStyle(.borderedProminent)
                        .disabled(engine.status.santaFlying)
                }
                ToyCard(icon: "flame.fill", tint: .orange, title: "Campfire",
                        detail: "A crackling campfire by the Dock. Its heat melts the snow on windows above it.") {
                    HStack {
                        Toggle("Lit", isOn: $settings.campfireOn).toggleStyle(.switch)
                        Spacer()
                        Toggle("Sound", isOn: $settings.campfireSound).disabled(!settings.campfireOn)
                    }
                }
                ToyCard(icon: "thermometer.snowflake", tint: .cyan, title: "Freeze the Screen",
                        detail: "A thin, clear film of ice creeps across your screen. Drag to scrape it; double-click to thaw. It can also freeze over while you're away.") {
                    VStack(alignment: .leading, spacing: 8) {
                        Button(engine.status.frozen ? "Thaw the Screen" : "Freeze the Screen") { engine.toggleFrost() }
                            .buttonStyle(.borderedProminent)
                        Picker("When idle", selection: $settings.idleFreezeMinutes) {
                            ForEach(Settings.idleChoices.indices, id: \.self) { i in
                                Text(Settings.idleChoices[i].0).tag(Settings.idleChoices[i].1)
                            }
                        }
                        Toggle("Thaw when I'm back", isOn: $settings.idleThawOnReturn)
                            .disabled(settings.idleFreezeMinutes == 0)
                    }
                }
                ToyCard(icon: "mountain.2.fill", tint: .indigo, title: "Bury My Desktop",
                        detail: "A blizzard buries the Dock in deep snow, then a big plough truck digs you out.") {
                    Button("Bury My Desktop in Snow") { engine.buryDesktop() }
                        .buttonStyle(.borderedProminent)
                        .disabled(engine.status.ploughing)
                }
                ToyCard(icon: "truck.box.fill", tint: .yellow, title: "Snowplough",
                        detail: "Little snowcats clear the snow along the Dock and across the tops of your windows. They come out by themselves when it gets deep.") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Button("The Dock") { engine.sendSnowcat() }
                            Button("Window Tops") { engine.ploughWindows() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(engine.status.ploughing)
                        Toggle("Come by themselves", isOn: $settings.autoPlough)
                    }
                }
                ToyCard(icon: "lightbulb.2.fill", tint: .green, title: "Christmas Light Show",
                        detail: "Fairy lights along the tops of your windows. They can twinkle, or pulse to whatever your Mac is playing.") {
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("", selection: $settings.windowLights) {
                            Text("Off").tag(WindowLightMode.off)
                            Text("Twinkle").tag(WindowLightMode.twinkle)
                            Text("Music").tag(WindowLightMode.music)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        if settings.windowLights == .music {
                            MusicStatusLine(status: engine.status.music)
                        }
                    }
                }
                ToyCard(icon: "figure.and.child.holdinghands", tint: .blue, title: "Snowmen and Snowballs",
                        detail: "Hold ⌥ Option and sweep through a drift to roll a snowball. Stack three for a snowman. Drag anything to throw it, or bowl a ball into a row of snowmen.") {
                    Toggle("Pointer plays with the snow", isOn: $settings.cursorInteraction)
                }
            }
            .padding(20)
        }
    }
}

struct MusicStatusLine: View {
    let status: AudioMeter.Status

    var body: some View {
        HStack(spacing: 6) {
            switch status {
            case .listening:
                Image(systemName: "waveform").foregroundStyle(.green)
                Text("Listening to your Mac's audio").font(.caption)
            case .starting:
                ProgressView().controlSize(.small)
                Text("Asking for permission…").font(.caption)
            case .unavailable:
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                Text("Needs Screen Recording access; twinkling meanwhile.").font(.caption)
                Button("Open Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            case .off:
                Text("Not listening").font(.caption)
            }
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Decorations

struct DecorationsPage: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var engine: SnowEngine

    var body: some View {
        Form {
            Section {
                Toggle("Lights along the top of the screen", isOn: $settings.lightsOn)
                Picker("Pattern", selection: $settings.lightPattern) {
                    Text("Steady").tag(LightPattern.steady)
                    Text("Twinkle").tag(LightPattern.twinkle)
                    Text("Chase").tag(LightPattern.chase)
                    Text("Breathe").tag(LightPattern.breathe)
                    Text("Party").tag(LightPattern.party)
                }
                .disabled(!settings.lightsOn)
                Picker("Colours", selection: $settings.lightPalette) {
                    Text("Classic").tag(LightPalette.classic)
                    Text("Warm White").tag(LightPalette.warmWhite)
                    Text("Icy Blue").tag(LightPalette.icy)
                }
                .pickerStyle(.segmented)
                .disabled(!settings.lightsOn)
            } header: {
                Text("Festive Lights")
            }
            Section {
                Picker("Tree", selection: $settings.treePlacement) {
                    Text("No tree").tag(TreePlacement.off)
                    Text("On the window you're using").tag(TreePlacement.window)
                    Text("On the ground").tag(TreePlacement.ground)
                }
                Button("Move the Tree to the Front Window") {
                    settings.treePlacement = .window
                    engine.moveTreeToFrontWindow()
                }
                .disabled(settings.treePlacement == .off)
            } header: {
                Text("Christmas Tree")
            } footer: {
                Text("The tree catches falling snow on its branches. Drag it anywhere, or throw it.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Wallpapers

struct WallpapersPage: View {
    @EnvironmentObject var wallpapers: WallpaperManager
    private let columns = [GridItem(.adaptive(minimum: 240), spacing: 18)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Winter wallpapers made for the snow. Click one to use it on all your displays.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore My Wallpaper") { wallpapers.restore() }
                        .disabled(!wallpapers.canRestore)
                }
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(wallpapers.wallpapers) { w in
                        WallpaperTile(wallpaper: w, selected: wallpapers.current == w.id) {
                            wallpapers.apply(w)
                        }
                    }
                }
                if wallpapers.wallpapers.isEmpty {
                    Text("No wallpapers were found in the app bundle.").foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .onAppear { wallpapers.refresh() }
    }
}

struct WallpaperTile: View {
    @EnvironmentObject var wallpapers: WallpaperManager
    let wallpaper: WallpaperManager.Wallpaper
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if let img = wallpapers.thumbnail(wallpaper) {
                        Image(nsImage: img).resizable().aspectRatio(16 / 9, contentMode: .fill)
                    } else {
                        Rectangle().fill(.quaternary).aspectRatio(16 / 9, contentMode: .fit)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3))
                .shadow(color: .black.opacity(hovering ? 0.25 : 0.12), radius: hovering ? 10 : 5, y: 3)
                .scaleEffect(hovering ? 1.02 : 1)
                HStack {
                    Text(wallpaper.title).font(.subheadline.weight(.medium))
                    if selected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

// MARK: - General

struct GeneralPage: View {
    @EnvironmentObject var settings: Settings
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSLog("\(AppInfo.name): login item change failed: \(error)")
                            openAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Toggle("Show this window when the app opens", isOn: $settings.showWindowAtLaunch)
                Toggle("Show a snowflake in the menu bar", isOn: $settings.showMenuBarIcon)
            } header: {
                Text("App")
            }
            Section {
                Toggle("Santa visits now and then", isOn: $settings.santaVisits)
                Toggle("Snowploughs come when the snow gets deep", isOn: $settings.autoPlough)
            } header: {
                Text("Surprises")
            }
            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                LabeledContent("Privacy", value: "No account, no network, no data collected")
                Button("Quit \(AppInfo.name)") { NSApp.terminate(nil) }
            } header: {
                Text("About")
            } footer: {
                Text("Closing this window keeps the snow falling. Click the Dock icon to come back here.")
            }
        }
        .formStyle(.grouped)
    }
}
