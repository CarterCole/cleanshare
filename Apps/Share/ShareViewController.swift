import LinkCleaner
import UIKit
import UniformTypeIdentifiers

/// "Copy Clean Link" in the share sheet: takes the shared URL/text, cleans it, puts it on
/// the clipboard and closes. Replaces the host app's own "Copy link" button.
final class ShareViewController: UIViewController {
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        label.text = "…"
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.backgroundColor = .secondarySystemBackground
        label.layer.cornerRadius = 14
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: 220),
            label.heightAnchor.constraint(equalToConstant: 64),
        ])
        Task { await run() }
    }

    @MainActor private func run() async {
        let shared = await firstSharedString()
        if let s = shared {
            let out = await LinkCleaner.cleanFully(s, expandShortLinks: SharedSettings.expandShortLinks)?.text ?? s
            UIPasteboard.general.string = out
            label.text = out == s ? "Copied ✓" : "Copied clean link ✓"
        } else {
            label.text = "Nothing to copy"
        }
        try? await Task.sleep(for: .milliseconds(600))
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func firstSharedString() async -> String? {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
                return url.absoluteString
            }
        }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let s = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String { return s }
        }
        return nil
    }
}
