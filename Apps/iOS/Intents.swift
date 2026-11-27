import AppIntents
import LinkCleaner
import UIKit

/// iOS doesn't let apps watch the clipboard, so the "hook" is a one-tap Shortcut:
/// bind "Clean Clipboard" to Back Tap (Settings → Accessibility → Touch → Back Tap)
/// or the Action button and tap it after copying.
struct CleanClipboardIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean Clipboard"
    static let description = IntentDescription("Strips tracking parameters from links on the clipboard.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let s = UIPasteboard.general.string else { return .result(value: "", dialog: "Clipboard is empty.") }
        guard let r = await LinkCleaner.cleanFully(s, expandShortLinks: SharedSettings.expandShortLinks)
        else { return .result(value: s, dialog: "Already clean.") }
        UIPasteboard.general.string = r.text
        return .result(value: r.text, dialog: "Cleaned \(r.changes.count) link(s).")
    }
}

/// Composable version for Shortcuts: text in, clean text out.
struct CleanLinksIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean Links in Text"
    static let description = IntentDescription("Returns the text with tracking parameters stripped from every link.")
    static let openAppWhenRun = false

    @Parameter(title: "Text") var text: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: await LinkCleaner.cleanFully(text, expandShortLinks: SharedSettings.expandShortLinks)?.text ?? text)
    }
}

struct CleanShareShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CleanClipboardIntent(),
                    phrases: ["Clean clipboard with \(.applicationName)", "\(.applicationName) clean clipboard"],
                    shortTitle: "Clean Clipboard",
                    systemImageName: "link")
    }
}
