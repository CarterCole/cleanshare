import AppKit
import LinkCleaner
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
        app.run()
    }

    private let watcher = PasteboardWatcher()
    private var item: NSStatusItem!
    private let lastItem = NSMenuItem(title: "No links cleaned yet", action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "", action: #selector(openPrivacy), keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "p")
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let expandItem = NSMenuItem(title: "Expand Short Share Links", action: #selector(toggleExpand), keyEquivalent: "")
    private var cleanedCount = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        setIcon("link")

        let menu = NSMenu()
        menu.delegate = self
        lastItem.isEnabled = false
        for i in [pauseItem, loginItem, accessItem, expandItem] { i.target = self }
        expandItem.toolTip = "Opens vm.tiktok.com, reddit.com/…/s/…, a.co, pin.it and similar links once "
            + "(no cookies, destination page not loaded) to replace them with the real, cleaned link."
        menu.items = [lastItem, accessItem, .separator(), pauseItem, expandItem, loginItem, .separator(),
                      NSMenuItem(title: "Quit CleanShare", action: #selector(NSApp.terminate), keyEquivalent: "q")]
        item.menu = menu

        // First run: register as a login item so it's always on.
        if !UserDefaults.standard.bool(forKey: "didRegisterLogin") {
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "didRegisterLogin")
        }

        watcher.onClean = { [weak self] change in self?.didClean(change) }
        watcher.start()
    }

    private func didClean(_ c: LinkCleaner.Change) {
        cleanedCount += 1
        lastItem.title = "Cleaned \(cleanedCount): \(c.to.prefix(60))"
        lastItem.toolTip = "\(c.from)\n→ \(c.to)"
        setIcon("checkmark.circle.fill")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            setIcon(watcher.paused ? "link.badge.plus" : "link")
        }
    }

    private func setIcon(_ symbol: String) {
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "CleanShare")
        img?.isTemplate = true
        item.button?.image = img
        item.button?.appearsDisabled = watcher.paused
    }

    @objc private func togglePause() {
        watcher.paused.toggle()
        setIcon("link")
    }

    @objc private func toggleExpand() { watcher.expandShortLinks.toggle() }

    @objc private func toggleLogin() {
        let s = SMAppService.mainApp
        if s.status == .enabled { try? s.unregister() } else { try? s.register() }
    }

    @objc private func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")!)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        pauseItem.state = watcher.paused ? .on : .off
        expandItem.state = watcher.expandShortLinks ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        switch watcher.access {
        case .alwaysAllow:
            accessItem.isHidden = true
        case .alwaysDeny:
            accessItem.isHidden = false
            accessItem.title = "⚠︎ Clipboard access denied — open Settings…"
        default:
            accessItem.isHidden = false
            accessItem.title = "Set Paste access to “Allow” to skip prompts…"
        }
    }
}
