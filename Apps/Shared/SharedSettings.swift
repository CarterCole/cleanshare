import Foundation

/// Settings shared by the iOS app, the share extension and the Shortcuts actions via the
/// App Group (falls back to the app's own defaults in unsigned simulator builds).
enum SharedSettings {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: "group.com.cartertech.cleanshare") ?? .standard
    }

    /// Opt-in: follow short share links (vm.tiktok.com, reddit /s/, a.co…) over the network.
    static var expandShortLinks: Bool {
        get { defaults.bool(forKey: "expandShortLinks") }
        set { defaults.set(newValue, forKey: "expandShortLinks") }
    }
}
