# Auric — Project Structure & Architecture Reference

> **Native iOS Application Repository**: Auric is a native **Swift & SwiftUI** lossless music player for iPhone and iPad (`iOS 17.0+`, with adaptive Liquid Glass styling on `iOS 26+`). All product features, UI screens, audio playback, library management, and SQLite persistence live under `ios/Auric/`.

---

## 1. Repository File Tree

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.yml             # Structured bug report template
│   │   ├── config.yml                 # Issue template links to troubleshooting & security
│   │   └── feature_request.yml        # Structured feature request template
│   ├── PULL_REQUEST_TEMPLATE.md       # Pre-merge verification checklist
│   └── workflows/
│       ├── build-ios.yml              # macOS XcodeGen + xcodebuild IPA archive, verification & release workflow
│       └── verify-ci.yml              # Fast static verification of Swift sources, AppIcon & bundle ID
├── docs/
│   ├── assets/
│   │   └── auric-banner.svg                   # Animated SVG project header banner
│   ├── screenshots/
│   │   ├── home-library.png                   # Actual iOS screenshot: Home, Quick Play, Recently Added & Liquid Glass dock
│   │   ├── now-playing-full-bleed.png         # Actual iOS screenshot: Now Playing — Full-Bleed Poster view
│   │   ├── now-playing-floating.png           # Actual iOS screenshot: Now Playing — Floating Square Cover view
│   │   ├── now-playing-lyrics.png             # Actual iOS screenshot: Word-Synced Karaoke Lyrics view
│   │   └── settings-app-interface.png         # Actual iOS screenshot: Settings → App Interface customization view
│   ├── ARCHITECTURE.md                # Deep-dive into AVAudioEngine, FLACParser, GRDB SQLite & UI layer
│   ├── BUILD_AND_INSTALLATION.md      # Sideloading (AltStore/SideStore/Sideloadly) & local Xcode build guide
│   └── TROUBLESHOOTING.md             # Build, sideloading, USB-C DAC & library indexing diagnostics
├── ios/
│   ├── project.yml                    # XcodeGen project specification (source of truth for Auric.xcodeproj)
│   ├── README.md                      # Quick reference for the native iOS target
│   ├── scripts/
│   │   ├── build_clean_ipa.py         # Strict PKZIP 2.0 (minizip / Zip.swift safe) IPA builder & header auditor
│   │   ├── generate_icon.py           # Zero-dependency 1024x1024 8-bit RGB AppIcon.png generator
│   │   ├── package_ipa.sh             # Multi-strategy unsigned IPA packager & archive verifier
│   │   ├── verify_ios_project.py      # Static Swift delimiter, symbol, Info.plist & IPA pipeline verifier
│   │   └── verify_with_marmelroy_zip.sh # Live marmelroy/Zip v2.1.2 extraction harness
│   └── Auric/                         # === NATIVE iOS APPLICATION TARGET ("Auric" — 38 Swift Files) ===
│       ├── App/
│       │   ├── AuricApp.swift         # @main SwiftUI app entry point, root TabView, Mini Player accessory, Siri navigation
│       │   └── AppState.swift         # @Observable root state coordinator (library, playback, sorting, settings, Siri)
│       ├── Artwork/
│       │   ├── AnimatedArtworkView.swift  # Unified stage container for static & HLS/local animated covers
│       │   └── ArtworkCache.swift     # Disk + memory downsampled artwork cache & K-Means palette extraction
│       ├── Audio/
│       │   ├── AudioDecoder.swift     # Native AVAudioFile / lossless PCM decoder pipeline
│       │   ├── AudioPlayerEngine.swift# AVAudioEngine playback, gapless, crossfade, 6-band EQ, ReplayGain, Now Playing
│       │   ├── PlaybackQueueController.swift # Single-source-of-truth queue state & Fisher-Yates shuffle
│       │   └── SignalPath.swift       # Live audio format & bit-perfect signal path inspector model
│       ├── Library/
│       │   ├── FolderBookmarkManager.swift  # Security-scoped bookmarks for Files app / external USB-C drives
│       │   ├── LibraryScanner.swift   # Recursive audio folder scanner & incremental SQLite indexer
│       │   ├── M3UPlaylistCodec.swift # .m3u / .m3u8 playlist import & export
│       │   └── SmartPlaylistEvaluator.swift # Rule-based smart playlist filter engine
│       ├── Lyrics/
│       │   ├── LRCParser.swift        # Synced & enhanced word-level .lrc parser
│       │   ├── LyricsProvider.swift   # Automatic local-first (.ttml, .lrc, embedded, SQLite, LRCLIB) lyrics resolver
│       │   └── TTMLParser.swift       # Apple Music-style syllable/word-synced TTML parser
│       ├── Metadata/
│       │   ├── AVMetadataExtractor.swift  # AVFoundation tag & embedded artwork extraction
│       │   ├── AudioMetadataModels.swift  # Unified audio metadata data models
│       │   ├── FLACParser.swift       # Native binary FLAC STREAMINFO / Vorbis Comment / PICTURE parser
│       │   └── MusicBrainzService.swift   # Optional on-demand iTunes Search / MusicBrainz / Cover Art Archive lookup
│       ├── Persistence/
│       │   ├── AppDatabase.swift      # GRDB SQLite database, v1/v2/v3 migrations, FTS5 full-text search
│       │   └── Models.swift           # GRDB records (Track, Album, Artist, Playlist, Folder, Override)
│       ├── Resources/
│       │   ├── Info.plist             # Background audio mode, Files app sharing, FLAC UTType declarations
│       │   └── Assets.xcassets/
│       │       ├── AccentColor.colorset/
│       │       └── AppIcon.appiconset/
│       ├── Siri/
│       │   └── AuricSiriIntents.swift # iOS 27 Siri, App Intents, AudioStartingIntent, AppShortcutsProvider & CoreSpotlight
│       ├── UI/
│       │   ├── Components/
│       │   │   └── DesignSystem.swift # Apple Music Red theme, adaptive iOS 26 Liquid Glass modifiers, scrubber, volume, pickers
│       │   ├── Home/
│       │   │   └── HomeView.swift     # Customizable Home tab (Top Picks, Recently Played, Made for You, Favorites, Artists)
│       │   ├── Library/
│       │   │   ├── ArtistDetailView.swift   # Artist hero, Top Songs, Albums carousel
│       │   │   ├── LibraryView.swift        # Category list, universal sorting menus, Recently Added grid, Songs, Albums, Genres, Folders
│       │   │   ├── PlaylistsView.swift      # Standard & Smart Playlists list, sorting, non-destructive inside-playlist sort & drag reorder
│       │   │   └── TrackInfoSheetView.swift # Song Info editor, audio specs, on-demand artwork/metadata lookup
│       │   ├── NowPlaying/
│       │   │   ├── LyricsView.swift         # Synced word-by-word & line-by-line Apple Music-style lyrics
│       │   │   ├── MiniPlayerView.swift     # Floating Liquid Glass capsule mini player with swipe gestures
│       │   │   ├── NowPlayingView.swift     # Full-screen Now Playing (3 cover styles), artwork backdrop, transport, Playing Next queue, EQ sheet
│       │   │   └── SignalPathSheetView.swift# Live 3-stage Audio Quality / Signal Path sheet
│       │   ├── Search/
│       │   │   └── SearchView.swift         # Browse Categories cards, recent searches, scoped FTS5 search
│       │   └── Settings/
│       │       └── SettingsView.swift       # App Interface customization, Audio & Playback, 6-Band EQ, Library & Folders, About
│       └── Utilities/
│           ├── AppLogger.swift        # OSLog categories
│           ├── Formatters.swift       # Duration, sample rate, file size, canonical sorting
│           ├── Haptics.swift          # UIKit tactile feedback wrappers with global user preference toggle
│           └── SafeBinaryReader.swift # Bounds-checked binary reader for FLAC parsing
├── scripts/
│   └── docs-server.mjs                # Zero-dependency Node server rendering PROJECT_STRUCTURE.md on port 3000
├── package.json                       # Zero-dependency workspace runner manifest (runs docs server & iOS verifier)
├── PROJECT_STRUCTURE.md               # This file
├── README.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── LICENSE
├── SECURITY.md
├── THIRD_PARTY_NOTICES.md
└── metadata.json
```

---

## 2. Entry Point, Target & Configuration

- **Native Application Entry Point**: `ios/Auric/App/AuricApp.swift` (`@main struct AuricApp: App`).
- **Root State Container**: `ios/Auric/App/AppState.swift` (`@MainActor @Observable final class AppState`).
- **Xcode Project Spec**: `ios/project.yml` (managed with **XcodeGen**; auto-includes all 38 `.swift` files under `ios/Auric/`).
- **Target**: `Auric` (iOS Application)
  - **Bundle Identifier**: `com.paidguy.auric`
  - **Deployment Target**: `iOS 17.0` (iPhone & iPad, with `#if compiler(>=6.2)` / `if #available(iOS 26.0, *)` Liquid Glass `.glassEffect` & `.tabViewBottomAccessory` support)
  - **Swift Package Dependency**: `GRDB.swift` (`>= 6.29.3`)
- **App Resources & Manifest**:
  - `ios/Auric/Resources/Info.plist` (background audio, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`, `org.xiph.flac` UTType)
  - `ios/Auric/Resources/Assets.xcassets/` (`AppIcon.appiconset`, `AccentColor.colorset` set to Apple Music Red `#FA243C`)

---

## 3. Code Organization by Layer

### UI Screens & Reusable Components (`ios/Auric/UI/`)
- **Design System**: `UI/Components/DesignSystem.swift` — `AuricTheme`, `AppAppearanceMode`, `.auricGlassCard()` / `.auricGlassCapsule()`, `ArtworkImageView`, `PlaylistMosaicCoverView`, `QualityBadgeButton`, `CustomInteractiveScrubber`, `SystemVolumeSlider`, `AirPlayRoutePickerButton`, `DynamicArtworkBackdropView`, document pickers.
- **Tab Structure** (`App/AuricApp.swift`):
  1. **Home** — `UI/Home/HomeView.swift` (customizable sections: Top Picks, Recently Played, Made for You, Favorite Tracks, Artists)
  2. **Library** — `UI/Library/LibraryView.swift`, `ArtistDetailView.swift`, `PlaylistsView.swift`, `TrackInfoSheetView.swift` (with persistent ascending/descending sorting across Songs, Albums, Artists, Playlists, Inside-Playlists, Favorites, Genres, and Watched Folders)
  3. **Search** — `UI/Search/SearchView.swift`
  4. **Settings** — `UI/Settings/SettingsView.swift` (`App Interface` with Appearance, 3 Now Playing Cover Styles, Haptics, Motion Covers, Format Badges & Home Sections; `Audio & Playback`; `6-Band Parametric Equalizer`; `Library & Folders`; `About`)
- **Now Playing Experience**: `UI/NowPlaying/MiniPlayerView.swift`, `NowPlayingView.swift`, `LyricsView.swift`, `SignalPathSheetView.swift`, plus `Artwork/AnimatedArtworkView.swift`.

### Playback, Library, Persistence & Services
- **Audio Engine**: `Audio/AudioPlayerEngine.swift`, `Audio/AudioDecoder.swift`, `Audio/SignalPath.swift` (`AVAudioEngine`, gapless dual-player queue, crossfade, 6-band EQ, ReplayGain / Sound Check, Lock Screen / Control Center Now Playing).
- **Local Persistence**: `Persistence/AppDatabase.swift`, `Persistence/Models.swift` (on-device SQLite via GRDB with v1/v2/v3 schema migrations and FTS5 search).
- **Library & Indexing**: `Library/LibraryScanner.swift`, `Library/FolderBookmarkManager.swift`, `Library/SmartPlaylistEvaluator.swift`, `Library/M3UPlaylistCodec.swift`.
- **Metadata & Artwork**: `Metadata/FLACParser.swift`, `Metadata/AVMetadataExtractor.swift`, `Metadata/AudioMetadataModels.swift`, `Artwork/ArtworkCache.swift`.
- **Lyrics & Optional Network Lookups** *(client-side only, no backend server)*:
  - `Lyrics/LyricsProvider.swift`, `Lyrics/TTMLParser.swift`, `Lyrics/LRCParser.swift` (local sidecar/embedded first, automatic LRCLIB fallback).
  - `Metadata/MusicBrainzService.swift` (on-demand Apple iTunes Search, MusicBrainz, and Cover Art Archive lookup from Song Info).

---

## 4. Build, Test & Launch Workflow

All compilation and Simulator execution require **macOS with Xcode 16+** (or Xcode 26 for iOS 26 SDK Liquid Glass APIs) and **XcodeGen**.

### Local macOS Development & iOS Simulator
```bash
# 1. Run static verification (also works on Linux)
python3 ios/scripts/verify_ios_project.py

# 2. Generate Auric.xcodeproj from ios/project.yml
cd ios
xcodegen generate

# 3. Open in Xcode and Run (Cmd+R) on an iPhone Simulator or device
open Auric.xcodeproj
```

### Command-Line Build (macOS `xcodebuild`)
```bash
cd ios
xcodegen generate

# Build for iOS Simulator
xcodebuild build \
  -project Auric.xcodeproj \
  -scheme Auric \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 16'

# Build unsigned Release archive (mirrors CI)
xcodebuild archive \
  -project Auric.xcodeproj \
  -scheme Auric \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath build/Auric.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```

### CI / Automated Releases
- `.github/workflows/build-ios.yml` — Runs on macOS, generates `Auric.xcodeproj`, resolves GRDB, archives an unsigned `Auric.ipa`, verifies extraction against live `marmelroy/Zip` v2.1.2, publishes the `latest` release, and prunes older releases.
- `.github/workflows/verify-ci.yml` — Runs `ios/scripts/generate_icon.py` and `ios/scripts/verify_ios_project.py` on Ubuntu for fast PR checks.

---

## 5. Clear Boundary: App Code vs. Tooling vs. Docs

| Area | Path | Purpose |
| :--- | :--- | :--- |
| **Native iOS App** | `ios/Auric/**` | **Primary product** — all 38 Swift source files, SwiftUI views, audio engine, Siri App Intents, SQLite persistence, artwork, lyrics, and resources. |
| **iOS Project & Build Config** | `ios/project.yml`, `ios/scripts/**` | XcodeGen target spec, icon generator, IPA packager, and static verifier. |
| **CI / Automation** | `.github/workflows/**` | Automated macOS IPA builds, live `marmelroy/Zip` verification, release pruning, and static checks. |
| **Backend Server** | *(None)* | Auric is an offline-first native iOS app; optional metadata/lyrics lookups call public APIs directly from the iOS client. |
| **Documentation & Screenshots** | `PROJECT_STRUCTURE.md`, `README.md`, `docs/**` | Architecture, build instructions, actual iOS screenshots (`docs/screenshots/`), and project navigation. |
| **Workspace Docs Host** | `package.json`, `scripts/docs-server.mjs` | Zero-dependency Node script serving `PROJECT_STRUCTURE.md` and `docs/screenshots/` on port 3000 for container workspace preview environments. |
