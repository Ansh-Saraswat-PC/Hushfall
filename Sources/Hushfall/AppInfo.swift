import Foundation

/// The app's name as people see it. Shown in the menu, the About box and
/// alerts. Change it here and in `APP_NAME` in scripts/build-app.sh.
enum AppInfo {
    static var name: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "Hushfall"
    }
}
