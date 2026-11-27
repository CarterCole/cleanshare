import Foundation

/// A per-site rule. The first rule whose domain and path match wins.
struct SiteRule: Sendable {
    /// "x.com" matches x.com and any subdomain. "amazon.*" matches amazon.<any tld>.
    var domains: [String]
    /// Regex tested against the percent-encoded path.
    var path: String? = nil
    /// Whitelist: when set, every query param not listed is dropped.
    var keep: Set<String>? = nil
    /// Extra params to drop on top of the global list.
    var drop: Set<String> = []
    var rewritePath: (@Sendable (String) -> String?)? = nil
    var dropFragment = false

    func matches(host: String, path p: String) -> Bool {
        let hostOK = domains.contains { d in
            if d.hasSuffix(".*") {
                let base = String(d.dropLast(1)) // "amazon."
                return host.hasPrefix(base) || host.contains("." + base)
            }
            return host == d || host.hasSuffix("." + d)
        }
        guard hostOK else { return false }
        guard let path else { return true }
        return p.range(of: path, options: .regularExpression) != nil
    }
}

/// Sources: ClearURLs data.min.json, AdGuard URL Tracking filter, Brave clean-urls /
/// query-filter, Firefox query-stripping + StripOnShare, checked against real share URLs.
/// Params that are tracking on one site and functional on another (ref, source, s, t, a,
/// si, st, r, sk, var) are only ever dropped per-site.
enum Rules {
    // MARK: Global trackers (dropped on every site that has no whitelist)

    static let globalExact: Set<String> = [
        // ad click ids
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "gad_source", "gad_campaignid",
        "msclkid", "yclid", "ysclid", "ymclid", "ttclid", "twclid", "li_fat_id", "epik", "srsltid",
        "rb_clickid", "irclickid", "s_kwcid", "ef_id", "mkwid", "pcrid", "s_cid",
        // email / marketing automation
        "mc_cid", "mc_eid", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
        "mkt_tok", "vero_id", "vero_conv", "oly_anon_id", "oly_enc_id", "wickedid", "__s",
        "ml_subscriber", "ml_subscriber_hash", "ck_subscriber_id", "sms_click", "sms_source", "sms_uph",
        // social
        "igshid", "igsh", "ref_src", "ref_url", "fb_action_ids", "fb_action_types", "fb_source",
        "fb_ref", "action_object_map", "action_type_map", "action_ref_map",
        // analytics
        "_gl", "_ga", "_openstat", "spm", "guce_referrer", "guce_referrer_sig",
    ]
    static let globalPrefixes = ["utm_", "pk_", "mtm_", "piwik_", "matomo_", "hsa_", "cm_mmc", "_branch_"]

    static func isGlobalTracker(_ name: String) -> Bool {
        globalExact.contains(name) || globalPrefixes.contains { name.hasPrefix($0) }
    }

    static func isTrackingFragment(_ f: String) -> Bool {
        ["Echobox=", "utm_", "xtor=", "lnk="].contains { f.hasPrefix($0) }
    }

    // MARK: Never touch sign-in / OAuth URLs

    static let exemptHosts = ["accounts.google.com", "appleid.apple.com", "login.microsoftonline.com",
                              "login.live.com", "checkout.stripe.com", "auth0.com", "okta.com"]

    static func isExempt(host: String, path: String) -> Bool {
        exemptHosts.contains { host == $0 || host.hasSuffix("." + $0) }
            || path.range(of: #"/(oauth2?|authorize|sso|saml2?)(/|$)"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Redirect wrappers — the real destination is in a query param, unwrap offline.

    static let wrappers: [(rule: SiteRule, params: [String])] = [
        (SiteRule(domains: ["l.facebook.com", "lm.facebook.com", "l.instagram.com", "l.threads.com"], path: #"^/l\.php$|^/$"#), ["u"]),
        (SiteRule(domains: ["google.*"], path: #"^/url$"#), ["q", "url"]),
        (SiteRule(domains: ["youtube.com"], path: #"^/redirect$"#), ["q"]),
        (SiteRule(domains: ["linkedin.com"], path: #"^/safety/go"#), ["url"]),
        (SiteRule(domains: ["out.reddit.com"]), ["url"]),
        (SiteRule(domains: ["googleadservices.com"], path: #"/aclk$"#), ["adurl"]),
    ]

    static func unwrapTarget(_ c: URLComponents, host: String) -> String? {
        for w in wrappers where w.rule.matches(host: host, path: c.percentEncodedPath) {
            for p in w.params {
                if let v = c.queryItems?.first(where: { $0.name == p })?.value,
                   v.lowercased().hasPrefix("http://") || v.lowercased().hasPrefix("https://") { return v }
            }
        }
        return nil
    }

    // MARK: Path rewriters

    /// /<user>/status/<id>[/photo/1|/video/1|/analytics…] → /<user>/status/<id>
    static let tweetPath: @Sendable (String) -> String? = { p in
        guard let m = p.firstMatch(#"^/([^/]+(?:/web)?)/status(?:es)?/([0-9]+)"#) else { return nil }
        return "/\(m[0])/status/\(m[1])"
    }

    /// Any Amazon product URL → /dp/<ASIN>
    static let amazonPath: @Sendable (String) -> String? = { p in
        guard let m = p.firstMatch(#"/(?:dp|gp/product|gp/aw/d|o/ASIN)/([A-Z0-9]{10})(?:[/?]|$)"#) else { return nil }
        return "/dp/\(m[0])"
    }

    /// Drop Amazon's /ref=… path segment on non-product pages.
    static let amazonRef: @Sendable (String) -> String? = { p in
        guard let r = p.range(of: #"/ref=[^/]*$"#, options: .regularExpression) else { return nil }
        let out = String(p[..<r.lowerBound])
        return out.isEmpty ? "/" : out
    }

    /// /pin/<id>/sent/ → /pin/<id>/
    static let pinPath: @Sendable (String) -> String? = { p in
        p.firstMatch(#"^(/pin/[^/]+/)sent/?$"#)?.first
    }

    // MARK: Sites (order matters: specific paths before catch-alls)

    static let site: [SiteRule] = [
        // X / Twitter — a status link needs only user + id.
        SiteRule(domains: ["x.com", "twitter.com", "fxtwitter.com", "vxtwitter.com", "fixupx.com", "fixvx.com"],
                 path: #"^/[^/]+(/web)?/status(es)?/[0-9]+"#, keep: [], rewritePath: tweetPath, dropFragment: true),
        SiteRule(domains: ["x.com", "twitter.com"],
                 drop: ["s", "t", "a", "src", "cn", "cxt", "refsrc"]),

        // YouTube — keep v, t/start, list/index. `pp` is the viewer's search query.
        SiteRule(domains: ["youtube.com"], path: #"^/shorts/"#, keep: []),
        SiteRule(domains: ["youtube.com", "youtu.be"],
                 drop: ["si", "feature", "pp", "kw", "is", "ab_channel", "embeds_referring_euri",
                        "embeds_referring_origin", "embeds_euri", "source_ve_path", "app"]),

        // Music
        SiteRule(domains: ["open.spotify.com"], keep: ["t"]),
        SiteRule(domains: ["music.apple.com", "podcasts.apple.com", "itunes.apple.com", "books.apple.com"],
                 drop: ["ls", "app", "at", "ct", "itscg", "itsct", "uo", "mt", "ign-itscg", "ign-itsct"]),
        SiteRule(domains: ["soundcloud.com"], drop: ["si", "ref"]),

        // Meta — post codes are self-sufficient; img_index is the carousel slide.
        SiteRule(domains: ["instagram.com"], keep: ["img_index"]),
        SiteRule(domains: ["threads.net", "threads.com"], keep: []),
        SiteRule(domains: ["facebook.com", "fb.watch", "fb.com"],
                 drop: ["mibextid", "rdid", "share_url", "__cft__[0]", "__tn__", "ref", "refsrc", "hc_ref",
                        "hc_location", "fref", "__xts__[0]", "eid", "paipv", "sfnsn", "sfns", "extid",
                        "tracking", "idorvanity", "acontext", "notif_id", "notif_t", "comment_tracking",
                        "_rdr", "_rdc"]),

        // TikTok — video/photo ids are self-sufficient (`_t` is a per-user id).
        SiteRule(domains: ["tiktok.com"], path: #"^/@[^/]*/(video|photo)/[0-9]+"#, keep: []),
        SiteRule(domains: ["tiktok.com"],
                 drop: ["_t", "_r", "_d", "is_from_webapp", "sender_device", "web_id", "share_app_id",
                        "share_item_id", "share_link_id", "share_author_id", "social_sharing", "tt_from",
                        "u_code", "timestamp", "user_id", "sec_user_id", "sec_uid", "checksum", "refer",
                        "referer_url", "referer_video_id", "embed_source", "enter_from", "enter_method",
                        "is_copy_url", "preview_pb"]),

        // Reddit
        SiteRule(domains: ["reddit.com", "redd.it"],
                 drop: ["share_id", "rdt", "ref", "ref_source", "ref_campaign", "$deep_link", "$3p",
                        "correlation_id", "post_fullname", "post_index", "target_user", "sh", "web3x"]),

        // LinkedIn — `rcm` is a member URN (the sharer).
        SiteRule(domains: ["linkedin.com"], path: #"^/(posts|feed/update|pulse)/"#, keep: []),
        SiteRule(domains: ["linkedin.com"],
                 drop: ["trk", "trkinfo", "trkemail", "trackingid", "trackingcode", "lipi", "lici", "licu",
                        "midtoken", "midsig", "rcm", "refid", "original_referer", "origin", "ebp",
                        "alternatechannel", "otptoken"]),

        // Pinterest / Snapchat / Twitch
        SiteRule(domains: ["pinterest.com", "pinterest.co.uk", "pinterest.ca"], path: #"^/pin/"#,
                 keep: [], rewritePath: pinPath),
        SiteRule(domains: ["snapchat.com"], drop: ["share_id", "sid", "locale", "sc_referrer", "sc_ua"]),
        SiteRule(domains: ["twitch.tv"], drop: ["tt_medium", "tt_content", "tt_campaign"]),

        // Shopping — keep variant/seller selectors (Amazon psc/smid, eBay var, Target preselect).
        SiteRule(domains: ["amazon.*"], path: #"/(dp|gp/product|gp/aw/d|o/ASIN)/[A-Z0-9]{10}"#,
                 keep: ["psc", "smid"], rewritePath: amazonPath, dropFragment: true),
        SiteRule(domains: ["amazon.*"],
                 drop: ["ref", "ref_", "pd_rd_r", "pd_rd_w", "pd_rd_wg", "pd_rd_i", "pf_rd_p", "pf_rd_r",
                        "pf_rd_s", "pf_rd_t", "pf_rd_i", "pf_rd_m", "content-id", "crid", "sprefix", "dib",
                        "dib_tag", "qid", "linkcode", "linkid", "tag", "ascsubtag", "spia", "sp_csd",
                        "social_share", "starsleft", "skiptwisterog", "ufe", "_encoding", "hvadid",
                        "hvpos", "hvnetw", "hvrand", "hvpone", "hvptwo", "hvqmt", "hvdev", "hvdvcmdl",
                        "hvlocint", "hvlocphy", "hvtargid", "th"],
                 rewritePath: amazonRef),
        SiteRule(domains: ["ebay.com", "ebay.co.uk", "ebay.de", "ebay.ca", "ebay.com.au", "ebay.fr", "ebay.it"],
                 path: #"^/itm/"#, keep: ["var"]),
        SiteRule(domains: ["etsy.com"], path: #"^/listing/"#, keep: ["variation0", "variation1"]),
        SiteRule(domains: ["aliexpress.com", "aliexpress.us"], path: #"^/item/"#, keep: ["sku_id", "skuid"]),
        SiteRule(domains: ["walmart.com"], path: #"^/ip/"#, keep: ["selectedsellerid"]),
        SiteRule(domains: ["target.com"], path: #"^/p/"#, keep: ["preselect"], dropFragment: true),

        // Search — keep q / tbm / udm / tbs / start / hl / gl.
        SiteRule(domains: ["google.*"], path: #"^/search$"#,
                 drop: ["ved", "ei", "sa", "usg", "oq", "gs_lcrp", "gs_lp", "gs_lcp", "gs_ssp", "sourceid",
                        "ie", "oe", "uact", "sca_esv", "sca_upv", "sxsrf", "iflsig", "rlz", "bih", "biw",
                        "dpr", "aqs", "client", "sclient", "source", "uds", "prmd", "fbs", "sei", "ictx",
                        "cshid", "cs", "cd", "cad", "rct", "opi", "stick"]),
        SiteRule(domains: ["maps.app.goo.gl"], drop: ["g_st", "g_ep"]),

        // Publishing — keep gift/friend tokens (Medium sk, NYT unlocked_article_code, WSJ st).
        SiteRule(domains: ["medium.com"], drop: ["source", "gi"]),
        SiteRule(domains: ["substack.com"], drop: ["r", "triedredirect", "showwelcomeonshare", "isfreemail",
                                                    "publication_id", "post_id"]),
        SiteRule(domains: ["nytimes.com"], drop: ["smid", "smtyp", "sgrp", "ugrp", "referringsource",
                                                   "impression_id", "partner"]),
        SiteRule(domains: ["wsj.com"], drop: ["reflink", "mod"]),

        // Travel / homes / streaming
        SiteRule(domains: ["airbnb.com", "airbnb.co.uk", "airbnb.ca", "airbnb.com.au"],
                 drop: ["viralityentrypoint", "unique_share_id", "slcid", "s", "slug", "source_impression_id",
                        "previous_page_section_name", "federated_search_id", "search_type", "source",
                        "sharer_id", "c", "euid", "_set_bev_on_new_domain"]),
        SiteRule(domains: ["zillow.com"], drop: ["rtoken"]),
        SiteRule(domains: ["netflix.com"], path: #"^/([a-z]{2}(-[a-z]{2})?/)?(title|watch)/"#, keep: []),
    ]
}

extension String {
    /// Capture groups (1…n) of the first match, or nil.
    func firstMatch(_ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: self, range: NSRange(startIndex..., in: self)), m.numberOfRanges > 1
        else { return nil }
        return (1..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: self).map { String(self[$0]) } ?? ""
        }
    }
}
