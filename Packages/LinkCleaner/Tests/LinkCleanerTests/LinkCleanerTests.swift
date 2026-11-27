import Foundation
import Testing
@testable import LinkCleaner

/// (input, expected) — expected nil means "leave untouched".
let fixtures: [(String, String?)] = [
    // X / Twitter
    ("https://x.com/yohaniddawela/status/2125440446579032342?a=UV23hq50ewmlNY0-55c&s=20",
     "https://x.com/yohaniddawela/status/2125440446579032342"),
    ("https://twitter.com/jack/status/20?s=46&t=AbCdEf", "https://twitter.com/jack/status/20"),
    ("https://x.com/jack/status/20/photo/1?s=20", "https://x.com/jack/status/20"),
    ("https://mobile.twitter.com/i/web/status/20?ref_src=twsrc%5Etfw", "https://mobile.twitter.com/i/web/status/20"),
    ("https://x.com/jack/status/20", nil),
    ("https://x.com/search?q=swift&src=typed_query", "https://x.com/search?q=swift"),
    ("x.com/jack/status/20?s=20", "x.com/jack/status/20"),

    // YouTube — keep v / t / list
    ("https://youtu.be/dQw4w9WgXcQ?si=AbC123xyz", "https://youtu.be/dQw4w9WgXcQ"),
    ("https://youtu.be/dQw4w9WgXcQ?si=AbC123xyz&t=42", "https://youtu.be/dQw4w9WgXcQ?t=42"),
    ("https://www.youtube.com/watch?v=dQw4w9WgXcQ&pp=ygUJcmljayByb2xs&ab_channel=RickAstley",
     "https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
    ("https://www.youtube.com/watch?v=abc&list=PL123&index=2", nil),
    ("https://youtube.com/shorts/abcdEFGH123?si=xyz&feature=share", "https://youtube.com/shorts/abcdEFGH123"),

    // Spotify / Apple
    ("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=8f1e2b3c4d5e6f70", "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"),
    ("https://music.apple.com/us/album/x/1440833098?i=1440833375&ls=1&app=music",
     "https://music.apple.com/us/album/x/1440833098?i=1440833375"),

    // Meta
    ("https://www.instagram.com/reel/C9xYzAbCdEf/?igsh=MWQ1ZGUxMzBkMA==", "https://www.instagram.com/reel/C9xYzAbCdEf/"),
    ("https://www.instagram.com/p/C9xYzAbCdEf/?img_index=2&igsh=abc", "https://www.instagram.com/p/C9xYzAbCdEf/?img_index=2"),
    ("https://www.threads.net/@zuck/post/C8abcDEF?xmt=AQGz&slof=1", "https://www.threads.net/@zuck/post/C8abcDEF"),
    ("https://www.facebook.com/watch/?v=123456789&mibextid=abc123", "https://www.facebook.com/watch/?v=123456789"),
    ("https://www.facebook.com/permalink.php?story_fbid=1&id=2&rdid=abc", "https://www.facebook.com/permalink.php?story_fbid=1&id=2"),

    // TikTok / Reddit / LinkedIn
    ("https://www.tiktok.com/@user/video/7300000000000000000?is_from_webapp=1&sender_device=pc&web_id=123",
     "https://www.tiktok.com/@user/video/7300000000000000000"),
    ("https://www.reddit.com/r/swift/comments/abc123/title/?share_id=XyZ&utm_content=1&utm_medium=ios_app&utm_name=ioscss&utm_source=share&utm_term=1",
     "https://www.reddit.com/r/swift/comments/abc123/title/"),
    ("https://www.reddit.com/r/swift/comments/abc123/title/def456/?context=3", nil),
    ("https://www.linkedin.com/posts/someone_topic-activity-7200000000000000000-AbCd?utm_source=share&utm_medium=member_ios&rcm=ACoAA",
     "https://www.linkedin.com/posts/someone_topic-activity-7200000000000000000-AbCd"),

    // Shopping
    ("https://www.amazon.com/Some-Product-Name/dp/B08N5WRWNW/ref=sr_1_3?crid=2X&keywords=x&qid=1700000000&sr=8-3",
     "https://www.amazon.com/dp/B08N5WRWNW"),
    ("https://www.amazon.co.uk/gp/product/B08N5WRWNW?pf_rd_r=ABC&th=1", "https://www.amazon.co.uk/dp/B08N5WRWNW"),
    ("https://www.ebay.com/itm/123456789012?_trkparms=abc&_trksid=p123&var=55", "https://www.ebay.com/itm/123456789012?var=55"),

    // Search keeps q
    ("https://www.google.com/search?q=swift+regex&sca_esv=abc&ei=xyz&ved=0ahUK", "https://www.google.com/search?q=swift+regex"),

    // Real-world share URLs (from ClearURLs / AdGuard issue reports, Nov 2026)
    ("https://x.com/NASA/status/1383221042504638464?s=46&t=AbCdEfGh&cxt=HHwW", "https://x.com/NASA/status/1383221042504638464"),
    ("https://www.instagram.com/p/De0n2zrk3Ck/?utm_source=ig_web_copy_link&xtok=abc&srtk=def",
     "https://www.instagram.com/p/De0n2zrk3Ck/"),
    ("https://www.threads.com/@ailin.ai_/post/DejM_oyE0X8?xmt=AQG0abc&igshid=xyz",
     "https://www.threads.com/@ailin.ai_/post/DejM_oyE0X8"),
    ("https://www.facebook.com/Microsoft/videos/1146727983801479/?__cft__[0]=AZjAbC&__tn__=%2CO%2CP-R",
     "https://www.facebook.com/Microsoft/videos/1146727983801479/"),
    ("https://www.tiktok.com/@chargers/video/7424320489146944814?_r=1&_t=ZP-8abc",
     "https://www.tiktok.com/@chargers/video/7424320489146944814"),
    ("https://www.youtube.com/live/bKTbwiFpYuE?feature=share&t=10063", "https://www.youtube.com/live/bKTbwiFpYuE?t=10063"),
    ("https://open.spotify.com/playlist/3PNLOlV1Wh2aHe4s7J0I1l?si=KMfZRZS4SUCSG7WIAljASw&pi=jKU5pszGSaiIN",
     "https://open.spotify.com/playlist/3PNLOlV1Wh2aHe4s7J0I1l"),
    ("https://www.amazon.com/dp/B08N5WRWNW?ref=cm_sw_r_cso_cp_apin_dp_X&ref_=Y&social_share=Z&starsLeft=1&skipTwisterOG=1&psc=1&th=1",
     "https://www.amazon.com/dp/B08N5WRWNW?psc=1"),
    ("https://www.amazon.co.jp/dp/4592165594?linkCode=osi&th=1&psc=1", "https://www.amazon.co.jp/dp/4592165594?psc=1"),
    ("https://www.ebay.com/itm/395745737573?_skw=lamp&itmmeta=01J&hash=item5c24&itmprp=enc%3AAQA",
     "https://www.ebay.com/itm/395745737573"),
    ("https://www.aliexpress.com/item/1005004300540338.html?spm=a2g0o.detail.1&mp=1&pdp_npi=5%40dis",
     "https://www.aliexpress.com/item/1005004300540338.html"),
    ("https://www.netflix.com/gb/title/81019087?trkid=13747225&s=a&t=cp", "https://www.netflix.com/gb/title/81019087"),
    ("https://www.airbnb.com/rooms/756639798240652690?viralityEntryPoint=1&unique_share_id=abc&slcid=def&s=76&adults=1&slug=HUWi5EV8",
     "https://www.airbnb.com/rooms/756639798240652690?adults=1"),
    ("https://www.pinterest.com/pin/123456789012/sent/?invite_code=abc&sender=def&sfo=1",
     "https://www.pinterest.com/pin/123456789012/"),
    ("https://www.target.com/p/thing/-/A-12345678?preselect=12345679#lnk=sametab",
     "https://www.target.com/p/thing/-/A-12345678?preselect=12345679"),
    ("https://soundcloud.com/artist/track/s-AbCdE?si=abc123&utm_source=clipboard&utm_medium=text",
     "https://soundcloud.com/artist/track/s-AbCdE"),
    ("https://www.zillow.com/homedetails/1-Main-St/12345_zpid/?utm_source=txtshare&utm_medium=referral",
     "https://www.zillow.com/homedetails/1-Main-St/12345_zpid/"),

    // Gift / friend / variant tokens must survive
    ("https://www.nytimes.com/2026/01/01/tech/x.html?unlocked_article_code=1.xx.yy&smid=url-share",
     "https://www.nytimes.com/2026/01/01/tech/x.html?unlocked_article_code=1.xx.yy"),
    ("https://www.wsj.com/articles/x-123?st=abc123&mod=wsjreddit", "https://www.wsj.com/articles/x-123?st=abc123"),
    ("https://medium.com/@u/slug-abc123def456?sk=deadbeef&source=friends_link", "https://medium.com/@u/slug-abc123def456?sk=deadbeef"),
    ("https://www.amazon.com/s?k=lamp&s=price-asc-rank&sr=8-1&qid=1700000000", "https://www.amazon.com/s?k=lamp&s=price-asc-rank&sr=8-1"),
    ("https://www.walmart.com/ip/12345?selectedSellerId=0&athbdg=L1600", "https://www.walmart.com/ip/12345?selectedSellerId=0"),
    ("https://www.google.com/search?q=swift&hl=en&tbm=isch&ei=abc", "https://www.google.com/search?q=swift&hl=en&tbm=isch"),

    // Redirect wrappers unwrap offline, then clean
    ("https://www.google.com/url?sa=t&url=https%3A%2F%2Fexample.com%2Fa%3Futm_source%3Dx%26id%3D1&ved=abc",
     "https://example.com/a?id=1"),
    ("https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2F%3Ffbclid%3Dabc&h=AT0xyz", "https://example.com/"),

    // Sign-in / OAuth untouched
    ("https://accounts.google.com/o/oauth2/auth?client_id=x&utm_source=y", nil),
    ("https://example.com/oauth/authorize?client_id=x&utm_source=y", nil),

    // Global params on unknown sites
    ("https://example.com/post?id=7&utm_source=newsletter&fbclid=IwAR0abc", "https://example.com/post?id=7"),
    ("https://example.com/a?b=1", nil),
    ("https://example.com/#:~:text=hello", nil),
    ("https://example.com/story#Echobox=1700000000", "https://example.com/story"),
]

@Test(arguments: fixtures.indices)
func cleans(_ i: Int) {
    let (input, expected) = fixtures[i]
    #expect(LinkCleaner.clean(input) == expected, "\(input)")
    // Idempotent: cleaning the output again is a no-op.
    if let out = expected { #expect(LinkCleaner.clean(out) == nil, "not idempotent: \(out)") }
}

@Test func cleansLinksInsideText() throws {
    let text = "lol look https://x.com/a/status/1?s=20 and (https://youtu.be/xyz?si=abc). bye"
    let r = try #require(LinkCleaner.cleanText(text))
    #expect(r.text == "lol look https://x.com/a/status/1 and (https://youtu.be/xyz). bye")
    #expect(r.changes.count == 2)
}

@Test func leavesPlainTextAlone() {
    #expect(LinkCleaner.cleanText("just some words, no links") == nil)
    #expect(LinkCleaner.cleanText("email me at someone@example.com") == nil)
}

@Test func cleansHTMLAndRTF() throws {
    let html = #"<a href="https://x.com/a/status/1?a=Z&amp;s=20">tweet</a>"#
    #expect(LinkCleaner.cleanMarkup(html, html: true) == #"<a href="https://x.com/a/status/1">tweet</a>"#)
    let rtf = #"{\field{\*\fldinst{HYPERLINK "https://youtu.be/xyz?si=abc"}}{\fldrslt link}}"#
    #expect(LinkCleaner.cleanMarkup(rtf, html: false) == #"{\field{\*\fldinst{HYPERLINK "https://youtu.be/xyz"}}{\fldrslt link}}"#)
}

@Test func unwrapsInsideText() throws {
    let r = try #require(LinkCleaner.cleanText("check https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2F%3Ffbclid%3Dabc out"))
    #expect(r.text == "check https://example.com/ out")
}

// MARK: Short links (offline)

@Test(arguments: [
    "https://vm.tiktok.com/ZMMEdpFrD/", "https://vt.tiktok.com/ZSh2X7n2y/", "https://www.tiktok.com/t/ZP8vpwFEM/",
    "https://www.reddit.com/r/privacy/s/XaJ5kGdbva", "https://www.facebook.com/share/p/15WARbURCZ/",
    "https://fb.watch/9WktuN9j-z/", "https://pin.it/abc123", "https://a.co/d/abc1234", "https://amzn.to/3xyz",
    "https://spotify.link/abc", "https://www.instagram.com/share/abc", "https://t.co/abc",
])
func detectsShortLinks(_ s: String) throws {
    #expect(ShortLinks.isShortLink(try #require(URL(string: s))))
}

@Test(arguments: [
    "https://www.tiktok.com/@u/video/1", "https://www.reddit.com/r/privacy/comments/abc/", "https://www.facebook.com/",
    "https://a.co/", "https://x.com/a/status/1", "https://www.amazon.com/dp/B08N5WRWNW",
])
func ignoresNonShortLinks(_ s: String) throws {
    #expect(!ShortLinks.isShortLink(try #require(URL(string: s))))
}

@Test func rejectsBadLandings() throws {
    #expect(!ShortLinks.isUseful(try #require(URL(string: "https://www.tiktok.com/"))))
    #expect(!ShortLinks.isUseful(try #require(URL(string: "https://www.tiktok.com/foryou"))))
    #expect(!ShortLinks.isUseful(try #require(URL(string: "https://www.facebook.com/login/?next=x"))))
    #expect(ShortLinks.isUseful(try #require(URL(string: "https://www.tiktok.com/@u/video/7424320489146944814"))))
    #expect(ShortLinks.isUseful(try #require(URL(string: "https://www.reddit.com/r/privacy/comments/abc/t/"))))
}

@Test func noShortLinksNoNetwork() async {
    #expect(await ShortLinks.expand(in: "https://x.com/a/status/1 plain") == nil)
    #expect(await LinkCleaner.cleanFully("https://x.com/a/status/1?s=20", expandShortLinks: true)?.text == "https://x.com/a/status/1")
}

// MARK: Short links (live network — CLEANSHARE_NETWORK_TESTS=1 swift test)

@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEANSHARE_NETWORK_TESTS"] == "1"),
      arguments: ["https://vm.tiktok.com/ZMMEdpFrD/", "https://vt.tiktok.com/ZSh2X7n2y/",
                  "https://www.tiktok.com/t/ZP8vpwFEM/", "https://www.reddit.com/r/privacy/s/XaJ5kGdbva",
                  "https://www.facebook.com/share/p/15WARbURCZ/", "https://fb.watch/9WktuN9j-z/"])
func liveExpand(_ s: String) async throws {
    let out = await ShortLinks.resolve(try #require(URL(string: s)))
    print("LIVE \(s) -> \(out ?? "nil (left as is)")")
}
