import Foundation

/// Strips share/tracking junk from web links, offline and without touching anything that
/// isn't a recognised tracker. Pure Foundation: used by the macOS watcher, the iOS app,
/// the share extension and the Shortcuts actions.
public enum LinkCleaner {
    public struct Change: Equatable, Sendable {
        public let from: String
        public let to: String
    }

    /// Cleans every web link found in `text`. Returns nil when nothing changed.
    public static func cleanText(_ text: String) -> (text: String, changes: [Change])? {
        guard !text.isEmpty, text.utf16.count < 200_000, let detector else { return nil }
        let ns = text as NSString
        let out = NSMutableString(string: text)
        var changes: [Change] = []
        let matches = detector.matches(in: text, range: NSRange(location: 0, length: ns.length))
        for m in matches.reversed() {
            let raw = ns.substring(with: m.range)
            guard let cleaned = clean(raw) else { continue }
            out.replaceCharacters(in: m.range, with: cleaned)
            changes.append(Change(from: raw, to: cleaned))
        }
        return changes.isEmpty ? nil : (out as String, changes.reversed())
    }

    /// Cleans one URL string. Returns nil if it isn't a web URL or nothing was stripped.
    /// Scheme-less input ("x.com/a/status/1?s=20") is cleaned and returned scheme-less.
    public static func clean(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let hasScheme = lower.hasPrefix("http://") || lower.hasPrefix("https://")
        if !hasScheme, lower.contains("://") || lower.hasPrefix("mailto:") || lower.contains("@") { return nil }
        guard var c = URLComponents(string: hasScheme ? trimmed : "https://" + trimmed),
              let host = c.host?.lowercased(), host.contains("."),
              !Rules.isExempt(host: host, path: c.percentEncodedPath)
        else { return nil }
        if let target = Rules.unwrapTarget(c, host: host) { return clean(target) ?? target }
        guard apply(&c, host: host), var s = c.string else { return nil }
        if !hasScheme, s.hasPrefix("https://") { s.removeFirst("https://".count) }
        return s == trimmed ? nil : s
    }

    /// Cleans link targets inside rich text the clipboard carries alongside plain text:
    /// `href="…"` in HTML and `HYPERLINK "…"` fields in RTF.
    public static func cleanMarkup(_ markup: String, html: Bool) -> String? {
        let pattern = html ? #"href\s*=\s*"([^"]+)""# : #"HYPERLINK\s+"([^"]+)""#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let ns = markup as NSString
        let out = NSMutableString(string: markup)
        var changed = false
        for m in re.matches(in: markup, range: NSRange(location: 0, length: ns.length)).reversed() {
            let r = m.range(at: 1)
            var url = ns.substring(with: r)
            if html { url = url.replacingOccurrences(of: "&amp;", with: "&") }
            guard var cleaned = clean(url) else { continue }
            if html { cleaned = cleaned.replacingOccurrences(of: "&", with: "&amp;") }
            out.replaceCharacters(in: r, with: cleaned)
            changed = true
        }
        return changed ? out as String : nil
    }

    // MARK: - Engine

    /// Sync clean, then (opt-in) expand short share links over the network and clean those.
    public static func cleanFully(_ text: String, expandShortLinks: Bool) async -> (text: String, changes: [Change])? {
        let first = cleanText(text)
        guard expandShortLinks, let second = await ShortLinks.expand(in: first?.text ?? text) else { return first }
        return (second.text, (first?.changes ?? []) + second.changes)
    }

    static let detector =
        try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Applies the first matching site rule plus the global tracker list. Returns true if
    /// anything was removed. Remaining query items keep their original percent-encoding.
    static func apply(_ c: inout URLComponents, host: String) -> Bool {
        let path = c.percentEncodedPath
        let rule = Rules.site.first { $0.matches(host: host, path: path) }
        var changed = false

        if let rewrite = rule?.rewritePath, let p = rewrite(path), p != path {
            c.percentEncodedPath = p
            changed = true
        }
        if rule?.dropFragment == true, c.fragment != nil {
            c.fragment = nil
            changed = true
        }
        if let items = c.percentEncodedQueryItems {
            let kept = items.filter { item in
                let name = (item.name.removingPercentEncoding ?? item.name).lowercased()
                if let keep = rule?.keep { return keep.contains(name) }
                if Rules.isGlobalTracker(name) { return false }
                if rule?.drop.contains(name) == true { return false }
                return true
            }
            if kept.count != items.count || (kept.isEmpty && c.percentEncodedQuery != nil) {
                c.percentEncodedQueryItems = kept.isEmpty ? nil : kept
                changed = true
            }
        }
        if let f = c.fragment, Rules.isTrackingFragment(f) {
            c.fragment = nil
            changed = true
        }
        return changed
    }
}
