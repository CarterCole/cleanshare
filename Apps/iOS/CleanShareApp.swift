import LinkCleaner
import SwiftUI
import UIKit

@main
struct CleanShareApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var phase
    @State private var last: LinkCleaner.Change?
    @State private var expand = SharedSettings.expandShortLinks
    @State private var status = "Copy a link anywhere, then open CleanShare — or use the share sheet or Back Tap."

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // PasteButton reads the clipboard with no privacy prompt.
                    PasteButton(payloadType: String.self) { strings in
                        guard let s = strings.first else { return }
                        Task { @MainActor in clean(s) }
                    }
                    .labelStyle(.titleAndIcon)
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
                if let last {
                    Section("Last cleaned") {
                        Text(last.from).strikethrough().foregroundStyle(.secondary).font(.caption.monospaced())
                        Text(last.to).font(.callout.monospaced()).textSelection(.enabled)
                    }
                }
                Section {
                    Toggle("Expand short share links", isOn: $expand)
                        .onChange(of: expand) { _, v in SharedSettings.expandShortLinks = v }
                } footer: {
                    Text("Opens vm.tiktok.com, reddit.com/…/s/…, a.co, pin.it and similar links once — no cookies, destination page not loaded — to swap them for the real, cleaned link. Off means CleanShare never touches the network.")
                }
                Section("Everywhere else") {
                    Label("Share → “Copy Clean Link” from X, Instagram, TikTok, Safari…", systemImage: "square.and.arrow.up")
                    Label("Shortcuts → “Clean Clipboard”, bound to Back Tap or the Action button", systemImage: "hand.tap")
                    Label("Settings → CleanShare → Paste from Other Apps → Allow, to skip the paste prompt", systemImage: "gear")
                }
            }
            .navigationTitle("CleanShare")
        }
        .onChange(of: phase) { _, p in if p == .active { autoClean() } }
    }

    /// On foreground: peek with detectPatterns (no prompt) and only read if it's a link.
    private func autoClean() {
        UIPasteboard.general.detectPatterns(for: [\.probableWebURL]) { @Sendable result in
            guard case .success(let found) = result, found.contains(\.probableWebURL) else { return }
            Task { @MainActor in
                if let s = UIPasteboard.general.string { clean(s) }
            }
        }
    }

    @MainActor private func clean(_ s: String) {
        status = "Cleaning…"
        Task { @MainActor in
            if let r = await LinkCleaner.cleanFully(s, expandShortLinks: SharedSettings.expandShortLinks) {
                UIPasteboard.general.string = r.text
                last = r.changes.last
                status = "Clipboard cleaned ✓"
            } else {
                status = "Clipboard already clean."
            }
        }
    }
}
