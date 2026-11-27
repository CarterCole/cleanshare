import Foundation

/// Opt-in: share links that hide the real URL (and often the sharer) behind a redirect.
/// Expanding one costs one request to the shortener. The redirect is captured and the
/// request stopped *before* the destination page loads, with no cookies and no cache.
public enum ShortLinks {
    static let patterns: [SiteRule] = [
        SiteRule(domains: ["vm.tiktok.com", "vt.tiktok.com"]),
        SiteRule(domains: ["tiktok.com"], path: #"^/t/"#),
        SiteRule(domains: ["instagram.com", "threads.com", "threads.net", "facebook.com"], path: #"^/share/"#),
        SiteRule(domains: ["fb.watch"]),
        SiteRule(domains: ["reddit.com"], path: #"^/r/[^/]+/s/"#),
        SiteRule(domains: ["pin.it"]),
        SiteRule(domains: ["api.pinterest.com"], path: #"^/url_shortener/"#), // pin.it hop
        SiteRule(domains: ["a.co"], path: #"^/d/"#),
        SiteRule(domains: ["amzn.to", "amzn.eu", "amzn.asia"]),
        SiteRule(domains: ["spotify.link", "share.google", "search.app", "lnkd.in", "ebay.us", "etsy.me",
                           "abnb.me", "on.soundcloud.com", "go.bsky.app", "t.snapchat.com", "t.co",
                           "a.aliexpress.com"]),
    ]

    public static func isShortLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), url.path.count > 1 else { return false }
        return patterns.contains { $0.matches(host: host, path: url.path) }
    }

    /// True if `text` contains at least one expandable short link (no network).
    public static func contains(_ text: String) -> Bool { !candidates(in: text).isEmpty }

    /// Expands and cleans every short link in `text`. Links that fail, time out, or land on
    /// a homepage / login wall are left as they were. Returns nil when nothing changed.
    public static func expand(in text: String, timeout: TimeInterval = 5) async -> (text: String, changes: [LinkCleaner.Change])? {
        let found = candidates(in: text)
        guard !found.isEmpty else { return nil }
        let resolved = await withTaskGroup(of: (Int, String?).self) { group in
            for (i, c) in found.enumerated() {
                group.addTask { (i, await resolve(c.url, timeout: timeout)) }
            }
            var out: [Int: String] = [:]
            for await (i, s) in group { if let s { out[i] = s } }
            return out
        }
        guard !resolved.isEmpty else { return nil }
        let out = NSMutableString(string: text)
        var changes: [LinkCleaner.Change] = []
        for (i, c) in found.enumerated().reversed() {
            guard let to = resolved[i] else { continue }
            out.replaceCharacters(in: c.range, with: to)
            changes.append(.init(from: c.raw, to: to))
        }
        return (out as String, changes.reversed())
    }

    /// Follows one short link and returns the cleaned destination, or nil.
    public static func resolve(_ url: URL, timeout: TimeInterval = 5) async -> String? {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let tracker = RedirectTracker()
        _ = try? await session.data(for: req, delegate: tracker)
        guard let landed = tracker.landed else { return nil }
        let s = landed.absoluteString
        let cleaned = LinkCleaner.clean(s) ?? s
        guard let u = URL(string: cleaned), isUseful(u) else { return nil }
        return cleaned
    }

    // MARK: - Internals

    static let userAgent = "CleanShare/1.0 (link cleaner; expands share links)"

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieAcceptPolicy = .never
        c.httpShouldSetCookies = false
        c.urlCache = nil
        c.timeoutIntervalForRequest = 5
        c.timeoutIntervalForResource = 8
        return URLSession(configuration: c)
    }()

    private struct Candidate: Sendable { let range: NSRange; let raw: String; let url: URL }

    private static func candidates(in text: String) -> [Candidate] {
        guard let detector = LinkCleaner.detector else { return [] }
        let ns = text as NSString
        return detector.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let raw = ns.substring(with: m.range)
            let lower = raw.lowercased()
            let full = lower.hasPrefix("http://") || lower.hasPrefix("https://") ? raw : "https://" + raw
            guard let url = URL(string: full), isShortLink(url) else { return nil }
            return Candidate(range: m.range, raw: raw, url: url)
        }
    }

    /// Rejects the failure modes seen in the wild: homepage bounces (TikTok sends ~2/3 of
    /// stale short links to "/"), login walls (Facebook), and loops back to a shortener.
    static func isUseful(_ u: URL) -> Bool {
        guard let host = u.host?.lowercased(), u.path.count > 1, !isShortLink(u) else { return false }
        if u.path.range(of: #"/(login|signin|sign_in|accounts/login|checkpoint|consent)\b"#,
                        options: [.regularExpression, .caseInsensitive]) != nil { return false }
        if host.hasSuffix("tiktok.com"), u.path.range(of: #"/(video|photo)/"#, options: .regularExpression) == nil { return false }
        return true
    }
}

/// Lets redirects run while they stay on short-link hosts; stops at the first hop that
/// leaves, recording it, so the destination page itself is never requested.
private final class RedirectTracker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _landed: URL?
    private var hops = 0
    var landed: URL? { lock.withLock { _landed } }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        guard let next = request.url else { return nil }
        return lock.withLock {
            hops += 1
            if ShortLinks.isShortLink(next), hops < 8 { return request }
            _landed = next
            return nil
        }
    }
}
