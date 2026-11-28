# Build, Sideloading & Installation Guide

This guide covers all supported ways to build, verify, package, and install **Auric** (`com.paidguy.auric` / `@paidguy/auric`).

---

## 1. Automated Unsigned `.ipa` Build via GitHub Actions (No Mac Required)

Auric includes a zero-configuration GitHub Actions workflow ([`.github/workflows/build-ios.yml`](../.github/workflows/build-ios.yml)) that compiles the native iOS app on a `macos-15` runner and packages an unsigned `Auric.ipa`.

### Steps:
1. Fork or push this repository to GitHub.
2. Open the **Actions** tab in your GitHub repository and select **Build iOS IPA**.
3. Click **Run workflow** (or push a commit to `main`).
4. The workflow automatically:
   - Generates the `1024×1024` 24-bit RGB `AppIcon.png` via `python3 ios/scripts/generate_icon.py`.
   - Runs `python3 ios/scripts/verify_ios_project.py` to verify all Swift sources and confirm `APP_BUNDLE_ID: com.paidguy.auric`.
   - Generates `Auric.xcodeproj` using `xcodegen`.
   - Resolves `GRDB.swift` (`v6.29.3`) via Swift Package Manager.
   - Compiles a `Release` archive for `iphoneos` and packages `Auric.ipa`.
5. Download `Auric.ipa` from either:
   - The workflow run’s **Artifacts** section (`Auric-ipa`), or
   - Your repository’s **Releases** page (`latest`).

---

## 2. Sideloading `Auric.ipa` on iPhone / iPad (Free Apple ID)

Auric uses **zero** paid Apple Developer entitlements (no iCloud, CarPlay, Push Notifications, or App Groups), so it signs cleanly with any free Apple ID.

### Option A: AltStore or SideStore (Recommended for On-Device Refresh)
1. Install [AltStore](https://altstore.io/) or [SideStore](https://sidestore.io/) on your iPhone or iPad.
2. Download `Auric.ipa` directly on your device.
3. Open AltStore / SideStore → **My Apps** → tap **`+`** in the top-left corner → select `Auric.ipa`.
4. AltStore/SideStore will sign the bundle under your free Apple ID (`com.paidguy.auric.<TEAM_ID>`) and install **Auric**.

### Option B: Sideloadly (macOS / Windows / Linux)
1. Download and open [Sideloadly](https://sideloadly.io/).
2. Connect your iPhone or iPad via USB and tap **Trust This Computer** on the device.
3. Drag `Auric.ipa` into Sideloadly, enter your Apple ID email, and click **Start**.

### Enabling Developer Mode & Trusting Your Certificate (iOS 16+)
1. **Trust Certificate**: Open **Settings → General → VPN & Device Management**, select your Apple ID under *Developer App*, and tap **Trust**.
2. **Enable Developer Mode**: Open **Settings → Privacy & Security → Developer Mode**, toggle it **ON**, restart your device, and tap **Turn On** when prompted.

> **Note on the 7-Day Free Apple ID Refresh**:
> Apps sideloaded with a free Apple ID must be refreshed every 7 days. **Do not uninstall Auric** before refreshing—re-signing over the existing installation preserves your watched folders, playlists, EQ curves, and SQLite database.

---

## 3. Building the Native iOS App Locally on macOS

### Prerequisites
- **macOS 14.5+** with **Xcode 16.0+** installed
- **Python 3.10+** (included with Xcode Command Line Tools)
- **XcodeGen** (`brew install xcodegen`)

### Step-by-Step Build Commands

```bash
# 1. Clone the repository
git clone https://github.com/paidguy/Auric.git
cd Auric

# 2. Generate the 1024x1024 RGB AppIcon and run static verification
python3 ios/scripts/generate_icon.py
python3 ios/scripts/verify_ios_project.py

# 3. Generate Auric.xcodeproj from ios/project.yml
cd ios
xcodegen generate

# 4. Open in Xcode
open Auric.xcodeproj
```

Inside Xcode:
1. Select the **Auric** scheme and your connected iPhone/iPad (or an iOS Simulator).
2. In **Signing & Capabilities**, enable **Automatically manage signing** and select your Personal Team (Apple ID).
3. Press **Cmd + R** to build and run.

---

## 4. Building & Running the Interactive Web Audio Studio Companion

### Prerequisites
- **Node.js 20+** and **npm 10+**

### Commands

```bash
# 1. Install dependencies
npm install

# 2. Run the full verification suite (TypeScript + Vite build + iOS static verifier)
npm run verify

# 3. Start the local development server on port 3000
npm run dev

# 4. Build a production bundle into dist/
npm run build
```

---

## 5. Importing Local Music, Lyrics & Animated Covers

1. **Watched Folders (`On My iPhone` / USB-C Drives)**:
   - In Auric, tap **Add Folder** (in Library or Settings → *On My iPhone & Watched Folders*) and choose any directory containing `.flac`, `.alac`, `.m4a`, `.wav`, `.aiff`, or `.mp3` files.
2. **Sidecar Synced Lyrics (`.ttml` / `.lrc`)**:
   - Place a `.ttml` or `.lrc` file in the same directory with the exact same base filename as your audio track (e.g., `01 - Solaris Nocturne.flac` and `01 - Solaris Nocturne.lrc`).
3. **Sidecar Animated Artwork (`.mp4` / `.mov` / `.gif`)**:
   - Place `cover.mp4`, `animated.mp4`, or `<Track Name>.mp4` in the album directory. Auric strips any embedded audio track from the video loop so your DAC's bit-perfect sample rate is never interrupted.
