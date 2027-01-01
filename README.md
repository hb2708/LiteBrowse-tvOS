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

### Option 1: Mac with Xcode Only (No Terminal, Homebrew, or Third-Party Tools)
A ready-to-open **`LiteBrowse.xcodeproj`** is included in this repository, so you only need Apple's official Xcode.

1. **Download the project:**
   - Download the ZIP from [main.zip](https://github.com/hb2708/LiteBrowse-tvOS/archive/refs/heads/main.zip) *(or run `git pull` if you cloned with git)*.
   - Unzip it and double-click **`LiteBrowse.xcodeproj`** to open it in Xcode.

2. **Pair the Apple TV wirelessly** *(same Wi-Fi/home network)*:
   - On the **Apple TV**: open **Settings → Remotes and Devices → Remote App and Devices** and stay on that screen.
   - In **Xcode** (top menu bar): **Window → Devices and Simulators** → click the Apple TV under *Discovered* → click **Pair** → enter the **PIN** shown on the TV.
   - Once it shows as connected, close the Devices window.

3. **Set signing in Xcode:**
   - Click **LiteBrowse** (top blue project icon in the left sidebar) → select the **LiteBrowse** target → open **Signing & Capabilities**.
   - Check **Automatically manage signing**.
   - Under **Team**, pick an Apple ID *(if empty, click **Add Account…** and sign in with any free Apple ID)*.
   - If Xcode reports that the identifier is already taken, change **Bundle Identifier** slightly (e.g., `com.yourname.litebrowse`).

4. **Install & launch on the TV:**
   - In Xcode's top-center bar (next to `LiteBrowse`), click the device dropdown and pick your **Apple TV** *(not a Simulator)*.
   - Click **▶ Run** (or press **`Cmd + R`**).
   - Wait ~15–30 seconds — **LiteBrowse** installs and launches on the Apple TV automatically. When prompted on TV, tap **Allow** for Local Network access so the Phone QR remote works.

5. **Clean up *(optional)*:**
   - Close Xcode, remove your Apple ID in **Xcode → Settings → Accounts** if you added it on someone else's Mac, and delete the downloaded folder.

> *Developers:* `xcodegen generate` is only needed if you modify `project.yml` and want to regenerate `LiteBrowse.xcodeproj`.

### Option 2: Directly from your iPhone (FlareStore)
1. In **FlareStore** on your iPhone (paired to your Apple TV on the same Wi-Fi), add this source URL:
   ```
   https://raw.githubusercontent.com/hb2708/LiteBrowse-tvOS/main/altstore/source.json
   ```
   *(Or download `LiteBrowse-v1.0.0.ipa` from [Releases](https://github.com/hb2708/LiteBrowse-tvOS/releases/latest) and import it manually.)*
2. Tap **Install** to sign with your Apple ID and send it wirelessly to your Apple TV.

### Option 3: Mac / Windows / Linux without Xcode (ATVLoadly)
1. Install [ATVLoadly](https://github.com/bitxeno/atvloadly) (on macOS: `brew install --cask bitxeno/tap/atvloadly`, or download the Windows/Docker release) and grab `LiteBrowse-v1.0.0.ipa` from [Releases](https://github.com/hb2708/LiteBrowse-tvOS/releases/latest).
2. On the Apple TV, open **Settings → Remotes and Devices → Remote App and Devices**.
3. Open ATVLoadly's dashboard, pair your Apple TV with the PIN shown on screen, sign in with your Apple ID, select `LiteBrowse-v1.0.0.ipa`, and click **Install**.

### Option 4: Mac or Windows (Sideloadly)
1. Download [Sideloadly](https://sideloadly.io/) and `LiteBrowse-v1.0.0.ipa` from [Releases](https://github.com/hb2708/LiteBrowse-tvOS/releases/latest).
2. Pair your Apple TV on Wi-Fi (*Settings → Remotes and Devices → Remote App and Devices*).
3. Drop the `.ipa` into Sideloadly, enter your Apple ID, and click **Start**.

*Note: Apps signed with a free Apple ID expire after 7 days and need to be re-signed (ATVLoadly and Sideloadly can auto-refresh this). A paid Apple Developer account or certificate signs for 1 year.*

## Local Wi-Fi Remote Privacy

The Phone-to-TV remote runs strictly on your local home Wi-Fi network (default port `8765`, zero cloud traffic, zero analytics). You can turn it off anytime from the **Phone Remote** screen inside LiteBrowse.
