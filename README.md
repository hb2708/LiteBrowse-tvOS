# LiteBrowse for Apple TV (tvOS)

An ultra-lightweight, fast, zero-dependency native Apple TV web browser built with SwiftUI, a thin Objective-C runtime wrapper around tvOS's built-in `WebKit.framework` (`WKWebView`), and a built-in Phone-to-TV Wi-Fi remote.

> **Important:** Because Apple omits `WebKit` from the public tvOS SDK, LiteBrowse loads `WKWebView` dynamically at runtime. It cannot be distributed on the App Store and must be sideloaded onto your Apple TV.

## Features

- **Tiny & fast native app** — Zero third-party packages or bundled web engines. Release builds compile with `-Osize`, dead-code stripping, and full symbol stripping.
- **Phone-to-TV QR URL Sender** — Built-in local Wi-Fi HTTP server (`Network.framework`) + CoreImage QR code. Scan from your phone camera to paste URLs, search Google, bookmark pages, and scroll/navigate without typing on the TV.
- **Siri Remote Cursor & Scroll modes** — Smoothly glide a virtual pointer (clickpad ring or touch surface) or switch to direct page scrolling.
- **Bookmarks & Quick-Launch Start Page** — Saved locally on the Apple TV with easy bookmark management.
- **Lightweight Tabs** — Open links in new tabs (`target="_blank"` automatically opens a tab), switch, and close tabs cleanly.
- **Desktop / Mobile User-Agent & Zoom** — Toggle macOS Safari Desktop vs iPhone Mobile UA and zoom from `75%` to `200%`.
- **Native Web Form Input** — Tapping text/search/password fields opens the native tvOS keyboard (works seamlessly with your iPhone's Apple TV Remote keyboard too).

## Siri Remote Controls

| Action | Cursor Mode | Scroll Mode |
| --- | --- | --- |
| Swipe touchpad / hold arrow ring | Move cursor (auto-scrolls at edges) | Scroll web page |
| Tap Select | Click link / focus text input | Show mode switch tip |
| Hold Select (~0.45s) | Switch to Scroll mode | Switch to Cursor mode |
| Play / Pause | Open / close Quick Menu | Open / close Quick Menu |
| Menu / Back | Go back (or Start Page / exit app) | Go back (or Start Page / exit app) |

## Install on Apple TV

The latest ready-to-sideload unsigned `.ipa` is published on [GitHub Releases](https://github.com/hb2708/LiteBrowse-tvOS/releases/latest).

### Option 1: Directly from your iPhone (FlareStore)
1. In **FlareStore** on your iPhone (paired to your Apple TV on the same Wi-Fi), add this source URL:
   ```
   https://raw.githubusercontent.com/hb2708/LiteBrowse-tvOS/main/altstore/source.json
   ```
   *(Or download `LiteBrowse-v1.0.0.ipa` from Releases and import it manually.)*
2. Tap **Install** to sign with your Apple ID and send it wirelessly to your Apple TV.

### Option 2: ATVLoadly (Web UI from your phone browser)
If you run [ATVLoadly](https://github.com/bitxeno/atvloadly) on a home server/NAS/Docker host, open its web UI on your phone, pair your Apple TV (*Settings → Remotes and Devices → Remote App and Devices*), upload `LiteBrowse-v1.0.0.ipa`, and click **Install**.

### Option 3: Mac or Windows (Sideloadly)
1. Download [Sideloadly](https://sideloadly.io/) and `LiteBrowse-v1.0.0.ipa`.
2. Pair your Apple TV on Wi-Fi (*Settings → Remotes and Devices → Remote App and Devices*).
3. Drop the `.ipa` into Sideloadly, enter your Apple ID, and click **Start**.

### Option 4: Build from Source (Xcode)
```bash
brew install xcodegen
xcodegen generate
open LiteBrowse.xcodeproj
```
Select your Team under **Signing & Capabilities**, pick your paired Apple TV, and click **Run**.

*Note: Apps signed with a free Apple ID expire after 7 days and need to be re-signed (many tools automate this). A paid Apple Developer account signs for 1 year.*

## Local Wi-Fi Remote Privacy

The Phone-to-TV remote runs strictly on your local home Wi-Fi network (default port `8765`, zero cloud traffic, zero analytics). You can turn it off anytime from the **Phone Remote** screen inside LiteBrowse.
