<div align="center">

<img src="ios/Auric/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Auric App Icon" width="116" height="116" style="border-radius: 26px;" />

# Auric

### Native iOS Bit-Perfect FLAC & Hi-Res Lossless Music Player

A refined, offline-first **Swift & SwiftUI** music player for iPhone and iPad combining an **Apple Music-grade interface** with a **64-bit `AVAudioEngine` playback pipeline**, **binary FLAC metadata parsing**, **word-synced TTML/LRC lyrics**, and **GRDB SQLite FTS5 indexing**.

[![Latest Release](https://img.shields.io/github/v/release/paidguy/auric?include_prereleases&label=Release&color=FA243C&logo=apple&logoColor=white)](https://github.com/paidguy/auric/releases/latest)
[![Build iOS IPA](https://img.shields.io/github/actions/workflow/status/paidguy/auric/build-ios.yml?branch=main&label=iOS%20IPA%20Build&logo=githubactions&logoColor=white)](https://github.com/paidguy/auric/actions/workflows/build-ios.yml)
[![Verify CI](https://img.shields.io/github/actions/workflow/status/paidguy/auric/verify-ci.yml?branch=main&label=Static%20Verification&logo=swift&logoColor=white)](https://github.com/paidguy/auric/actions/workflows/verify-ci.yml)
[![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B%20%7C%20iOS%2026-000000?logo=apple&logoColor=white)](./ios/project.yml)
[![Swift](https://img.shields.io/badge/Swift-5.0%2B%20%7C%20SwiftUI-F05138?logo=swift&logoColor=white)](./ios/Auric)
[![Bundle ID](https://img.shields.io/badge/Bundle%20ID-com.paidguy.auric-1C1C1E)](./ios/project.yml)
[![License](https://img.shields.io/badge/License-PolyForm%20Noncommercial%201.0.0-F5B731)](./LICENSE)
[![Stars](https://img.shields.io/github/stars/paidguy/auric?style=flat&color=FA243C)](https://github.com/paidguy/auric/stargazers)
[![Issues](https://img.shields.io/github/issues/paidguy/auric?color=6E6E73)](https://github.com/paidguy/auric/issues)
[![Pull Requests](https://img.shields.io/github/issues-pr/paidguy/auric?color=6E6E73)](https://github.com/paidguy/auric/pulls)

<br />

<img src="docs/assets/auric-banner.svg" alt="Auric — Native iOS Hi-Res Lossless Music Player Banner" width="100%" />

<br />

[**Download Latest IPA**](https://github.com/paidguy/auric/releases/latest) · [**Installation Guide**](#installation--downloads) · [**Feature Highlights**](#feature-highlights) · [**Architecture**](#architecture--signal-path) · [**Build from Source**](#building-from-source) · [**Troubleshooting**](./docs/TROUBLESHOOTING.md)

</div>

---

## Visual Overview

Auric is built natively in SwiftUI for **iOS 17.0+** (with adaptive **iOS 26 / iOS 27 Liquid Glass** `.glassEffect` and `.tabViewBottomAccessory` support), captured directly from the native iOS application:

<div align="center">
  <table>
    <tr>
      <td align="center" width="33%">
        <img src="docs/screenshots/home-library.png" alt="Auric Home Screen, Quick Play, Recently Added & Liquid Glass Tab Bar" width="100%" />
        <br />
        <sub><b>Home &amp; Liquid Glass Dock</b><br />Quick Play, Recently Added &amp; Floating Mini-Player</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/now-playing-full-bleed.png" alt="Auric Now Playing — Full-Bleed Hero Poster Presentation" width="100%" />
        <br />
        <sub><b>Now Playing — Full-Bleed Poster</b><br />Immersive Hero Stage &amp; Lossless Signal Badge</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/now-playing-floating.png" alt="Auric Now Playing — Floating Square Cover Presentation" width="100%" />
        <br />
        <sub><b>Now Playing — Floating Studio Card</b><br />Centered 1:1 Album Art &amp; Dynamic Mesh Backdrop</sub>
      </td>
    </tr>
  </table>
  <table>
    <tr>
      <td align="center" width="50%">
        <img src="docs/screenshots/now-playing-lyrics.png" alt="Auric Word-Synced Karaoke Lyrics with Optical Depth Blur" width="76%" />
        <br />
        <sub><b>Word-Synced Karaoke Lyrics</b><br />60fps Syllable Sweep &amp; Optical Depth Blur</sub>
      </td>
      <td align="center" width="50%">
        <img src="docs/screenshots/settings-app-interface.png" alt="Auric Settings — App Interface & Cover Presentation Customisation" width="76%" />
        <br />
        <sub><b>App Interface Customisation</b><br />Cover Styles, Backdrop Mesh &amp; Motion Artwork Controls</sub>
      </td>
    </tr>
  </table>
</div>

---

## Feature Highlights

### 1. Music Playback & Acoustic Engine
- **Native Lossless Decoding**: Plays local `.flac`, `.alac`, `.m4a`, `.wav`, `.aiff`, `.aac`, and `.mp3` files through a custom `AVAudioEngine` graph (`AudioPlayerEngine.swift` & `AudioDecoder.swift`) up to **32-bit / 192 kHz**.
- **True Gapless Pre-Scheduling**: Dual `AVAudioPlayerNode` architecture (`activePlayer` + `nextPlayer`) pre-buffers and schedules the upcoming track in the queue for sample-accurate transitions on live and concept albums.
- **Equal-Power Crossfade**: Optional smooth crossfade (`1 s` to `12 s`) when Bit-Perfect Mode is off.
- **System Integration**: Full Lock Screen, Control Center, Dynamic Island, wired headset, Bluetooth, and AirPlay integration via `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`, plus automatic audio interruption and route-change handling.

### 2. Now Playing Experience
- **Dynamic Artwork Backdrop**: Extracts dominant, secondary, and accent colors from the current cover (`ArtworkCache.swift`) to drive an animated multi-stop ambient backdrop (`DynamicArtworkBackdropView`).
- **Interactive Cover Art & Gestures**: Physics-based spring scaling between playing (`100%`) and paused (`86%`) states, horizontal swipe left/right to skip tracks with tactile haptic feedback, and optional local `.mp4` / `.mov` / `.gif` motion cover loops (`AnimatedArtworkView.swift`).
- **Precision Scrubber & Quality Pill**: Expanding touch scrubber with live elapsed/remaining timestamps and a centered **Audio Quality Badge** (`Hi-Res Lossless`, `Lossless`, or codec label) that opens the **Signal Path Inspector**.
- **Inline Lyrics & Playing Next Queue**: Dedicated bottom bar toggles smoothly between the main artwork stage, word/line-synced **Lyrics**, **AirPlay Route Picker**, and the interactive **Playing Next** queue (with Shuffle, Repeat All/One, Autoplay infinity toggle, drag-to-reorder, and swipe-to-remove).

### 3. Music Organisation & Universal Sorting
- **Persistent Sorting Everywhere**: Every library and playlist screen includes a dedicated sorting menu with ascending/descending order indicators and automatic `UserDefaults` / SQLite persistence:
  - **Songs**: Title (`A–Z` / `Z–A`), Artist, Album, Recently Added, Recently Played, Duration.
  - **Albums**: Album Title, Artist, Release Year, Recently Added.
  - **Artists**: Artist Name, Number of Songs, Recently Added.
  - **Playlists**: Custom Order (manual drag-and-drop persisted in SQLite), Playlist Name, Date Created, Recently Updated.
  - **Inside Playlists**: Non-destructive view sorting by **Custom / Manual Order**, **Title**, **Artist**, **Album**, **Duration**, **Date Added**, or **Track Number**—changing the sort view never overwrites your manual playlist order unless you explicitly reorder tracks in Custom mode.
  - **Favorites, Genres & Watched Folders**: Dedicated sorting menus tailored to each view.

### 4. Playlists & Smart Playlists
- **Manual Playlists**: Create, rename, delete, and reorder playlists; add single or multiple tracks with duplicate protection; swipe to remove or drag to reorder tracks.
- **`.m3u` / `.m3u8` Import & Export**: Full standards-compliant playlist import and export (`M3UPlaylistCodec.swift`) with relative and filename fallback matching.
- **Rule-Based Smart Playlists**: Dynamic evaluation engine (`SmartPlaylistEvaluator.swift`) with built-in and custom rules (`Lossless Audio`, `Hi-Res Audio >= 88.2 kHz`, `Favorites`, `Top 25 Most Played`, `Recently Added`, genre, artist, play count, and sample rate filters).

### 5. Library Management & Offline Listening
- **100% Offline Local Architecture**: All tracks, playlists, artwork thumbnails, and lyrics are indexed on-device in a concurrent **GRDB SQLite WAL** database (`AppDatabase.swift`) with **FTS5** full-text prefix search (`tracks_fts`).
- **Security-Scoped Watched Folders**: Link folders directly from the iOS `Files` app (`On My iPhone`, iPad storage, or external USB-C SSDs/flash drives) using persistent iOS security-scoped bookmarks (`FolderBookmarkManager.swift`) without duplicating large audio files.
- **Pure-Swift Binary FLAC Parser**: Reads `STREAMINFO` (exact bit depth, sample rate, channel count, total samples), `VORBIS_COMMENT` tags (including `ISRC` and `REPLAYGAIN_*`), and embedded `PICTURE` blocks (`FLACParser.swift` & `SafeBinaryReader.swift`) without loading audio frames into memory.
- **Song Info & Non-Destructive Tag Editor**: Inspect complete file specifications and edit Title, Artist, Album, Album Artist, Genre, Year, Track/Disc numbers, or cover art (`TrackInfoSheetView.swift`), with optional on-demand metadata/artwork lookup via Apple iTunes Search, MusicBrainz, and Cover Art Archive (`MusicBrainzService.swift`).

### 6. Synced Lyrics Engine
- **Local-First Resolution**: Automatically discovers sidecar `.ttml` (Apple Music syllable/word-synced XML via `TTMLParser.swift`), sidecar `.lrc` (line and `<mm:ss.xx>` enhanced word timestamps via `LRCParser.swift`), and embedded lyrics tags, with automatic `LRCLIB` lookup and local SQLite caching (`LyricsProvider.swift`).
- **Interactive Lyrics View**: Auto-scrolling blurred lyrics lines with tap-to-seek and live word-by-word progress fill (`LyricsView.swift`).

### 7. Interface Customisation (`Settings › App Interface`)
- **Appearance Mode**: Switch between **System**, **Light**, and **Dark** themes.
- **Now Playing Cover Style**: Choose between **Immersive Full-Bleed**, **Floating Studio Card**, and **Minimal Framed** cover presentations via interactive visual preview cards.
- **Home & Interaction Preferences**: Toggle global **Haptic Feedback**, **Animated Motion Covers**, **Lossless Format Badges**, and customize visible **Home Screen Sections** (`Top Picks`, `Recently Played`, `Made For You`, `Favorite Tracks`, `Artists`).

### 8. Audio & Playback Settings
- **Bit-Perfect Mode**: Bypasses software EQ and gain stages (`0.0 dBFS`) and requests native track sample-rate switching (`44.1 kHz` – `192 kHz`) on compatible external USB-C DACs.
- **6-Band Parametric Equalizer**: Biquad EQ (`60 Hz`, `230 Hz`, `910 Hz`, `3.6 kHz`, `10 kHz`, `16 kHz`) with `-12 dB` to `+12 dB` preamp headroom and built-in acoustic presets (`Flat`, `Acoustic`, `Bass Boost`, `Classical`, `Electronic`, `Jazz`, `Late Night`, `Loudness`, `Rock`, `Vocal Boost`, `Custom`).
- **ReplayGain / Sound Check**: Supports **Off**, **Track Gain**, and **Album Gain** normalization modes with adjustable preamp (`-6 dB` to `+6 dB`).
- **Live Signal Path Inspector**: Tap the Now Playing quality badge at any time to verify the 3-stage chain (**Source File** → **Auric Audio Engine** → **Hardware Output Route & Active Sample Rate**).

### 9. iOS 27 Siri, App Intents & Spotlight Integration (`AuricSiriIntents.swift`)
- **Voice & Natural-Language Playback (`AudioPlaybackIntent`)**: Play songs, albums, artists, playlists, favorites, lossless tracks, or contextual track numbers hands-free with Siri (`"Play Zaroor in Auric"`, `"Shuffle my favorites in Auric"`, `"Play track 3 in Auric"`).
- **Contextual On-Screen Intelligence (`NSUserActivity` & `AppEntity`)**: Album, Artist, Playlist, and Now Playing screens donate live `NSUserActivity` and contextual state so commands like `"Play this album in Auric"`, `"Add this song to my favorites in Auric"`, and `"Play this song next in Auric"` act on what you are currently viewing or listening to.
- **Complete Transport & Queue Voice Control**: Pause, resume, skip forward/back, toggle Fisher–Yates shuffle, change repeat mode (`Off`, `Repeat All`, `Repeat One`), enqueue songs (`Play Next` / `Add to Queue`), favorite tracks,add songs to playlists, and search or open library views by voice.
- **CoreSpotlight Indexing (`IndexedEntity` & `CSSearchableIndex`)**: Automatically indexes songs, albums, artists, and playlists on-device so your local library is searchable from iOS Spotlight and Siri entity resolution with zero cloud dependencies.

---

## Installation & Downloads

### Direct Download (Unsigned iOS `.ipa`)

Every commit to `main` builds and verifies a clean, unsigned `Auric.ipa` on GitHub Actions and publishes it to the [**Latest Release**](https://github.com/paidguy/auric/releases/latest):

| Asset | Description | Direct Link |
| :--- | :--- | :--- |
| **`Auric.ipa`** | Unsigned iOS Release package (`arm64`, `iOS 17.0+`) verified against `marmelroy/Zip` v2.1.2, `unzip`, and `ditto` | [**Download `Auric.ipa`**](https://github.com/paidguy/auric/releases/latest/download/Auric.ipa) |
| **`Auric.ipa.sha256`** | SHA-256 checksum sidecar for download integrity verification | [**Download `Auric.ipa.sha256`**](https://github.com/paidguy/auric/releases/latest/download/Auric.ipa.sha256) |
| **All Release Assets** | Release notes, build-numbered `.ipa`, and `.xcarchive.zip` | [**View Latest Release**](https://github.com/paidguy/auric/releases/latest) |

### System Requirements
- **Operating System**: **iOS 17.0 or later** / **iPadOS 17.0 or later** (includes adaptive **iOS 26** Liquid Glass support).
- **Hardware**: Any `arm64` iPhone or iPad. External USB-C DAC recommended for bit-perfect `88.2 kHz` – `192 kHz` sample-rate switching.
- **Apple Developer Account**: **Free Apple ID** (Auric uses zero paid entitlements—no iCloud, Push Notifications, or App Groups—so it signs cleanly with any personal Apple ID).

### How to Install (Sideloading)

#### Method 1: AltStore or SideStore (Recommended for On-Device Refresh)
1. Install [AltStore](https://altstore.io/) or [SideStore](https://sidestore.io/) on your iPhone or iPad.
2. Download **[`Auric.ipa`](https://github.com/paidguy/auric/releases/latest/download/Auric.ipa)** in Safari.
3. Open **AltStore** or **SideStore** → navigate to **My Apps** → tap **`+`** in the top-left corner → select `Auric.ipa`.
4. Once installed, trust your developer certificate in **Settings → General → VPN & Device Management** and ensure **Settings → Privacy & Security → Developer Mode** is enabled.

#### Method 2: Sideloadly (macOS / Windows / Linux)
1. Download and launch [Sideloadly](https://sideloadly.io/).
2. Connect your iPhone or iPad via USB and tap **Trust This Computer**.
3. Drag `Auric.ipa` into Sideloadly, enter your Apple ID, and click **Start**.

#### Method 3: Feather, ESign, KSign, or TrollStore
1. Download **[`Auric.ipa`](https://github.com/paidguy/auric/releases/latest/download/Auric.ipa)** (or the build-numbered `Auric-b<N>.ipa` asset on the [Latest Release](https://github.com/paidguy/auric/releases/latest) page to bypass Safari filename caching).
2. Import the `.ipa` into your signer and sign/install as usual. (`Auric.ipa` is packaged with strict PKZIP 2.0 headers and verified in CI against `marmelroy/Zip` v2.1.2 to guarantee zero `Zip.ZipError 1` extraction failures.)

### Updating Auric Without Losing Your Library
When installing a newer `Auric.ipa` release or refreshing your 7-day free Apple ID signature:
- **Install directly over the existing Auric app** using the same signing tool and Apple ID.
- **Do not delete Auric first**—installing over the existing app preserves your SQLite database, playlists, custom sort orders, watched folder bookmarks, and EQ presets.

---

## Architecture & Signal Path

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                     Local Audio Files & Watched Folders                      │
│       FLAC (16/24/32-bit) · ALAC · WAV · AIFF · M4A / AAC · MP3 · M3U8       │
└───────────────────┬──────────────────────────────────────┬───────────────────┘
                    │                                      │
      [Indexing & Metadata Pipeline]            [Real-Time Playback Graph]
                    │                                      │
                    ▼                                      ▼
┌───────────────────────────────────────┐  ┌───────────────────────────────────┐
│ FLACParser + AVMetadataExtractor      │  │ AudioDecoder (AVAudioFile PCM)    │
│ • Binary STREAMINFO & Vorbis Comments │  │ • Dual AVAudioPlayerNode Gapless  │
│ • Embedded PICTURE -> ArtworkCache    │  └───────────────┬───────────────────┘
└───────────────────┬───────────────────┘                  │
                    │                        ┌─────────────┴─────────────┐
                    ▼                        │ Bit-Perfect Mode Enabled? │
┌───────────────────────────────────────┐    └─────┬───────────────┬─────┘
│ AppDatabase (GRDB SQLite WAL + FTS5)  │          │ YES           │ NO
│ • tracks, albums, artists, playlists  │          ▼               ▼
│ • tracks_fts prefix search index      │  ┌───────────────┐ ┌─────────────────┐
│ • v1 / v2 / v3 schema migrations      │  │ Bypass EQ/DSP │ │ ReplayGain +    │
└───────────────────────────────────────┘  │ Lock 0.0 dBFS │ │ 6-Band Biquad   │
                                           │ Request Native│ │ Parametric EQ + │
                                           │ Sample Rate   │ │ Crossfade       │
                                           └───────┬───────┘ └────────┬────────┘
                                                   └─────────┬────────┘
                                                             ▼
                                           ┌───────────────────────────────────┐
                                           │ Hardware Output & SignalPath      │
                                           │ USB-C DAC · Headphones · AirPlay  │
                                           └───────────────────────────────────┘
```

For an in-depth technical walkthrough of every subsystem, see **[`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md)**.

---

## Repository Structure

All application code lives under `ios/Auric/` (**38 Swift source files** organized by architectural domain):

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/                  # Bug report & feature request forms
│   ├── PULL_REQUEST_TEMPLATE.md         # PR checklist & design standards
│   └── workflows/
│       ├── build-ios.yml                # Automated macOS XcodeGen + xcodebuild IPA release pipeline
│       └── verify-ci.yml                # Fast static verification of Swift sources, AppIcon & bundle ID
├── docs/
│   ├── assets/                          # SVG hero banner
│   ├── screenshots/                     # Real iOS application screenshots (Home, Now Playing, Lyrics, Settings)
│   ├── ARCHITECTURE.md                  # Audio engine, FLAC parser & GRDB database architecture
│   ├── BUILD_AND_INSTALLATION.md        # Sideloading, XcodeGen & CI build instructions
│   └── TROUBLESHOOTING.md               # Build, sideloading & USB-C DAC diagnostics
├── ios/
│   ├── project.yml                      # XcodeGen project specification (source of truth)
│   ├── README.md                        # iOS target quick reference
│   ├── scripts/
│   │   ├── build_clean_ipa.py           # Strict PKZIP 2.0 IPA packager & byte-level header auditor
│   │   ├── generate_icon.py             # Zero-dependency 1024x1024 RGB AppIcon generator
│   │   ├── package_ipa.sh               # Multi-strategy unsigned IPA packager & extractor test runner
│   │   ├── verify_ios_project.py        # Static Swift delimiter, symbol, Info.plist & bundle ID verifier
│   │   └── verify_with_marmelroy_zip.sh # Live marmelroy/Zip v2.1.2 extraction harness
│   └── Auric/                           # === Native iOS Application Target (38 Swift Files) ===
│       ├── App/                         # AuricApp.swift (@main), AppState.swift (@Observable coordinator)
│       ├── Artwork/                     # ArtworkCache.swift (palette + caching), AnimatedArtworkView.swift
│       ├── Audio/                       # AudioPlayerEngine.swift, PlaybackQueueController.swift, AudioDecoder.swift, SignalPath.swift
│       ├── Library/                     # FolderBookmarkManager, LibraryScanner, M3UPlaylistCodec, SmartPlaylistEvaluator
│       ├── Lyrics/                      # LyricsProvider.swift, TTMLParser.swift, LRCParser.swift
│       ├── Metadata/                    # FLACParser.swift, AVMetadataExtractor, AudioMetadataModels, MusicBrainzService
│       ├── Persistence/                 # AppDatabase.swift (GRDB SQLite + FTS5), Models.swift
│       ├── Resources/                   # Info.plist, Assets.xcassets (AppIcon & AccentColor)
│       ├── Siri/                        # AuricSiriIntents.swift (iOS 27 App Intents, AppShortcutsProvider & CoreSpotlight)
│       ├── UI/
│       │   ├── Components/              # DesignSystem.swift (theme, Liquid Glass modifiers, scrubber, volume)
│       │   ├── Home/                    # HomeView.swift
│       │   ├── Library/                 # LibraryView.swift, PlaylistsView.swift, ArtistDetailView, TrackInfoSheetView
│       │   ├── NowPlaying/              # NowPlayingView.swift, MiniPlayerView, LyricsView, SignalPathSheetView
│       │   ├── Search/                  # SearchView.swift (scoped FTS5 search & category browse)
│       │   └── Settings/                # SettingsView.swift (App Interface, Audio, EQ, Library, About)
│       └── Utilities/                   # AppLogger.swift, Formatters.swift, Haptics.swift, SafeBinaryReader.swift
├── scripts/
│   └── docs-server.mjs                  # Lightweight local documentation server (port 3000)
├── CHANGELOG.md
├── CODE_OF_CONDUCT.md
├── CONTRIBUTING.md
├── LICENSE                              # PolyForm Noncommercial License 1.0.0
├── PROJECT_STRUCTURE.md                 # Detailed file-by-file module reference
├── README.md
├── SECURITY.md
└── THIRD_PARTY_NOTICES.md
```

---

## Technology Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Language & UI** | **Swift 5.0+ & SwiftUI** (`@Observable`, `async`/`await`, `actor`) | Declarative native iOS 17.0+ & iOS 26/27 Liquid Glass interface |
| **Audio Engine** | **CoreAudio & `AVAudioEngine`** (`AVAudioPlayerNode`, `AVAudioUnitEQ`) | Bit-perfect hardware sample-rate routing, gapless queue, 6-band EQ |
| **Siri & Spotlight** | **`AppIntents`, `AppShortcutsProvider` & `CoreSpotlight`** | Voice playback, queue control, contextual actions & Spotlight indexing |
| **Database & Search** | **[`GRDB.swift`](https://github.com/groue/GRDB.swift) (`v6.29.3`)** | Concurrent SQLite WAL persistence & `FTS5` full-text prefix search |
| **Binary Tag Parsing** | **Pure-Swift `FLACParser` + `AVFoundation`** | Zero-dependency FLAC `STREAMINFO`, `VORBIS_COMMENT` & `PICTURE` parser |
| **Lyrics Parsing** | **`TTMLParser` & `LRCParser`** | Word-by-word XML `.ttml` and synced/enhanced `.lrc` engines |
| **Project Generation** | **[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`ios/project.yml`)** | Deterministic `.xcodeproj` generation without `.pbxproj` conflicts |
| **CI & Packaging** | **GitHub Actions + `build_clean_ipa.py` + `marmelroy/Zip`** | Automated unsigned `.ipa` archiving and live extraction verification |

---

## Building from Source

### Prerequisites
- **macOS 14.5+** with **Xcode 16.0+** (or **Xcode 26+** for native iOS 26 Liquid Glass SDK features)
- **XcodeGen** (`brew install xcodegen`)
- **Python 3.10+** (standard library only; zero external `pip` packages required)

### Local Build & Simulator Execution

```bash
# 1. Clone the repository
git clone https://github.com/paidguy/auric.git
cd auric

# 2. Ensure the 1024x1024 RGB AppIcon and run static project verification
python3 ios/scripts/generate_icon.py
python3 ios/scripts/verify_ios_project.py

# 3. Generate Auric.xcodeproj via XcodeGen
cd ios
xcodegen generate

# 4. Open in Xcode and press Cmd + R to run on Simulator or device
open Auric.xcodeproj
```

### Command-Line Unsigned Release Archive

```bash
cd ios
xcodegen generate

xcodebuild archive \
  -project Auric.xcodeproj \
  -scheme Auric \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath build/Auric.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

# Package and verify a clean unsigned Auric.ipa
./scripts/package_ipa.sh build/Auric.xcarchive Auric.ipa com.paidguy.auric Auric
```

---

## Troubleshooting & FAQ

<details>
<summary><strong>Q: How do I link my FLAC library from the iOS Files app or an external USB-C SSD?</strong></summary>
<br />
Open Auric and tap <strong>Add Folder</strong> on the Home screen, Library tab, or under <strong>Settings → Library &amp; Folders → Add Watched Folder…</strong>. Select any folder in <em>On My iPhone</em> or an external USB-C drive. Auric stores a persistent read-only security-scoped bookmark and indexes your tracks in place without duplicating files.
</details>

<details>
<summary><strong>Q: Why does enabling Bit-Perfect Mode disable the 6-Band Equalizer and Crossfade?</strong></summary>
<br />
Bit-Perfect Mode guarantees that decoded PCM audio samples are delivered to CoreAudio at <code>0.0 dBFS</code> without software attenuation, biquad filtering, or crossfade mixing, and requests your external DAC's native hardware sample rate (<code>44.1 kHz</code> – <code>192 kHz</code>). Disable Bit-Perfect Mode whenever you want to use the 6-Band Parametric EQ, ReplayGain, or Crossfade.
</details>

<details>
<summary><strong>Q: Does changing the sort order inside a playlist overwrite my manual track order?</strong></summary>
<br />
No. Sorting inside a playlist by Title, Artist, Album, Duration, Date Added, or Track Number is a non-destructive view sort. Switching the playlist sort menu back to <strong>Custom Order</strong> immediately restores your manual drag-and-drop track sequence.
</details>

<details>
<summary><strong>Q: How do I use word-synced lyrics or animated album covers offline?</strong></summary>
<br />
Place a <code>.ttml</code> or <code>.lrc</code> file with the exact same base filename in the same folder as your audio track (e.g., <code>01 - Track.flac</code> and <code>01 - Track.ttml</code>). For motion covers, place <code>cover.mp4</code>, <code>artwork.mp4</code>, or <code>&lt;TrackFilename&gt;.mp4</code> (or <code>.mov</code> / <code>.gif</code>) in the album folder.
</details>

For additional diagnostics (XcodeGen setup, free Apple ID 7-day refresh, and USB-C DAC sample-rate verification), see **[`docs/TROUBLESHOOTING.md`](./docs/TROUBLESHOOTING.md)**.

---

## Community, Contributing & Security

- **Contributing Guidelines**: Please review **[`CONTRIBUTING.md`](./CONTRIBUTING.md)** and **[`CODE_OF_CONDUCT.md`](./CODE_OF_CONDUCT.md)** before opening a pull request.
- **Bug Reports & Feature Requests**: Open an issue using our structured **[GitHub Issue Templates](https://github.com/paidguy/auric/issues/new/choose)**.
- **Security Vulnerabilities**: Do not report security issues in public issues. Follow **[`SECURITY.md`](./SECURITY.md)** to submit a private vulnerability report via GitHub Security Advisories.

---

## License & Acknowledgements

- **License**: Auric is Copyright © 2026 **paidguy** and distributed under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)**. Personal, academic, educational, and non-commercial use, modification, and redistribution are permitted; commercial use is prohibited without prior written authorization.
- **Third-Party Notices**: Full copyright notices and permissive license texts for **[`GRDB.swift`](https://github.com/groue/GRDB.swift)** (MIT License by Gwendal Roué) and optional public metadata/lyrics endpoints (`LRCLIB`, `MusicBrainz`, `Cover Art Archive`, `Apple iTunes Search`) are documented in **[`THIRD_PARTY_NOTICES.md`](./THIRD_PARTY_NOTICES.md)**.
