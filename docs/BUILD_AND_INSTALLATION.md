# Build, Sideloading & Installation Guide

This guide covers all supported ways to download, sideload, build, verify, and package **Auric** (`com.paidguy.auric`).

---

## 1. Direct Download & Automated GitHub Actions `.ipa` Builds

Auric includes an automated GitHub Actions workflow ([`.github/workflows/build-ios.yml`](../.github/workflows/build-ios.yml)) that compiles the native iOS app on macOS, verifies extraction with live `marmelroy/Zip` v2.1.2, and publishes an unsigned `Auric.ipa` to the [**Latest Release**](https://github.com/paidguy/auric/releases/latest).

### Downloading From GitHub Releases
1. Open the [**Latest Release**](https://github.com/paidguy/auric/releases/latest) page.
2. Download **[`Auric.ipa`](https://github.com/paidguy/auric/releases/latest/download/Auric.ipa)** (or the build-numbered `Auric-b<N>.ipa` asset) directly to your iPhone, iPad, or computer.
3. *(Optional)* Verify the download checksum against `Auric.ipa.sha256`:
   ```bash
   shasum -a 256 -c Auric.ipa.sha256
   ```

### Building on Your Own Fork via GitHub Actions (No Mac Required)
1. Fork this repository on GitHub.
2. Open the **Actions** tab and select **Build iOS IPA**.
3. Click **Run workflow** (or push a commit to `main`).
4. The workflow automatically:
   - Generates the `1024×1024` 8-bit RGB `AppIcon.png` via `python3 ios/scripts/generate_icon.py`.
   - Runs `python3 ios/scripts/verify_ios_project.py` to audit all 36 Swift sources, `Info.plist`, and `com.paidguy.auric`.
   - Generates `Auric.xcodeproj` using `xcodegen`.
   - Resolves `GRDB.swift` (`v6.29.3`) via Swift Package Manager.
   - Compiles a `Release` archive for `iphoneos`, packages `Auric.ipa` via `ios/scripts/package_ipa.sh`, verifies extraction with `marmelroy/Zip` v2.1.2, publishes the `latest` release, and cleans up older releases.

---

## 2. Sideloading `Auric.ipa` on iPhone / iPad (Free Apple ID)

Auric uses **zero** paid Apple Developer entitlements (no iCloud containers, Push Notifications, or App Groups), so it signs cleanly with any free Apple ID on **iOS 17.0 or later**.

### Option A: AltStore or SideStore (Recommended for On-Device Refresh)
1. Install [AltStore](https://altstore.io/) or [SideStore](https://sidestore.io/) on your iPhone or iPad.
2. Download `Auric.ipa` directly on your device.
3. Open AltStore / SideStore → **My Apps** → tap **`+`** in the top-left corner → select `Auric.ipa`.
4. AltStore/SideStore signs the bundle under your free Apple ID and installs **Auric**.

### Option B: Sideloadly (macOS / Windows / Linux)
1. Download and open [Sideloadly](https://sideloadly.io/).
2. Connect your iPhone or iPad via USB and tap **Trust This Computer** on the device.
3. Drag `Auric.ipa` into Sideloadly, enter your Apple ID email, and click **Start**.

### Option C: Feather, ESign, KSign, or TrollStore
1. Download `Auric.ipa` from the [**Latest Release**](https://github.com/paidguy/auric/releases/latest).
2. Import the `.ipa` into Feather, ESign, KSign, or TrollStore and install. Because `Auric.ipa` is built with strict PKZIP 2.0 headers (`ios/scripts/build_clean_ipa.py`) and tested against `marmelroy/Zip` v2.1.2 in CI, it extracts cleanly without `Zip.ZipError 1`.

### Enabling Developer Mode & Trusting Your Certificate
1. **Trust Certificate**: Open **Settings → General → VPN & Device Management**, select your Apple ID under *Developer App*, and tap **Trust**.
2. **Enable Developer Mode**: Open **Settings → Privacy & Security → Developer Mode**, toggle it **ON**, restart your device, and tap **Turn On** when prompted.

> **Updating & Refreshing Without Losing Data**:
> Apps sideloaded with a free Apple ID must be refreshed every 7 days. Always re-sign or install updates **directly over the existing Auric installation** without deleting the app first—this preserves your SQLite database, playlists, custom sort orders, watched folder bookmarks, and EQ presets.

---

## 3. Building the Native iOS App Locally on macOS

### Prerequisites
- **macOS 14.5+** with **Xcode 16.0+** (or **Xcode 26+** for iOS 26 Liquid Glass SDK support)
- **Python 3.10+** (included with Xcode Command Line Tools; uses standard library only)
- **XcodeGen** (`brew install xcodegen`)

### Step-by-Step Build Commands

```bash
# 1. Clone the repository
git clone https://github.com/paidguy/auric.git
cd auric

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

## 4. Importing Local Music, Lyrics & Animated Covers

1. **Watched Folders (`On My iPhone` / USB-C Drives)**:
   - In Auric, tap **Add Folder** (on Home, in Library, or under **Settings → Library & Folders → Add Watched Folder…**) and choose any directory containing `.flac`, `.alac`, `.m4a`, `.wav`, `.aiff`, `.aac`, or `.mp3` files.
2. **Sidecar Synced Lyrics (`.ttml` / `.lrc`)**:
   - Place a `.ttml` or `.lrc` file in the same directory with the exact same base filename as your audio track (e.g., `01 - Solaris Nocturne.flac` and `01 - Solaris Nocturne.ttml`).
3. **Sidecar Animated Artwork (`.mp4` / `.mov` / `.gif`)**:
   - Place `cover.mp4`, `artwork.mp4`, or `<TrackFilename>.mp4` in the album directory. Auric plays the motion loop muted with ambient audio mix mode so your DAC's bit-perfect sample rate is never interrupted.
