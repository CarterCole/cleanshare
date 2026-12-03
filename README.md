![CLEANSHARE](.github/banner.png)

# CleanShare

Strips share/tracking junk from links the moment you copy them.

`https://x.com/yohaniddawela/status/2125440446579032342?a=UV23hq50ewmlNY0-55c&s=20`
→ `https://x.com/yohaniddawela/status/2125440446579032342`

Native Swift, no dependencies, and no network calls unless you turn on **Expand Short Share
Links** (menu bar on macOS, toggle in the iOS app). That follows `vm.tiktok.com`, `reddit.com/r/…/s/…`,
`a.co/d/…`, `pin.it`, `fb.watch`, `t.co` and friends to the real link: one cookieless request to the
shortener, stopped at the first redirect that leaves it, so the destination page is never fetched.
`CLEANSHARE_NETWORK_TESTS=1 make test` runs it against live short links.

Explainer: https://cartercole.net/cleanshare

| Piece | Path | What it does |
|---|---|---|
| `LinkCleaner` | `Packages/LinkCleaner` | Rules engine (site rules + global tracker list), shared by every target |
| macOS agent | `Apps/Mac` | Menu-bar app. Watches `NSPasteboard.changeCount` every 150 ms and rewrites the clipboard in place: plain text, HTML `href`s and RTF links. Skips password-manager copies (`org.nspasteboard.ConcealedType`). |
| iOS app | `Apps/iOS` | Cleans the clipboard when opened, plus a no-prompt Paste & Clean button |
| Shortcuts | `Apps/iOS/Intents.swift` | **Clean Clipboard** (bind to Back Tap / Action button) and **Clean Links in Text** |
| Share extension | `Apps/Share` | **Copy Clean Link** in any share sheet, a replacement for the app's own "Copy link" |

## Build

```sh
make test      # rule fixtures
make install   # build, copy to ~/Applications, launch (registers as a login item on first run)
make ios       # simulator build; open CleanShare.xcodeproj to run on a phone
```

Requires `xcodegen` (`brew install xcodegen`).

## Permissions

- **macOS 15.4+**: System Settings → Privacy & Security → Paste from Other Apps → CleanShare → **Allow**.
  Until then it only reads the clipboard when `detectPatterns` says it holds a URL, so you get
  at most one prompt per copied link.
- **iOS**: Settings → CleanShare → Paste from Other Apps → **Allow**. iOS doesn't let apps watch
  the clipboard in the background, so the always-on hook there is Back Tap → *Clean Clipboard*,
  or the share sheet.

## Adding a site

Add a `SiteRule` in `Packages/LinkCleaner/Sources/LinkCleaner/Rules.swift` (`keep:` to whitelist
params, `drop:` to blacklist them, `rewritePath:` to canonicalise the path) and a fixture in
`Tests/LinkCleanerTests/LinkCleanerTests.swift`.
