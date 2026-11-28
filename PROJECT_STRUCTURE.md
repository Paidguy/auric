# Auric — Project Structure & Architecture Reference

> **THIS IS A NATIVE iOS APP REPOSITORY. THE NATIVE iOS APPLICATION IS THE PRIMARY PRODUCT. DO NOT MISTAKE IT FOR A WEB APPLICATION OR IMPLEMENT FEATURES EXCLUSIVELY IN A WEB PREVIEW.**

Auric is a native **Swift / SwiftUI** lossless music player for iOS (`iOS 17.0+`, with adaptive Liquid Glass styling on `iOS 26+`). There is **no web application, no browser preview, and no standalone backend server** in this repository. All product features, UI screens, audio playback, library management, and persistence live under `ios/Auric/`.

---

## 1. Repository File Tree

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/
│   ├── PULL_REQUEST_TEMPLATE.md
│   └── workflows/
│       ├── build-ios.yml              # macOS-15 XcodeGen + xcodebuild IPA archive & release workflow
│       └── verify-ci.yml              # Fast static verification of Swift sources, AppIcon & bundle ID
├── docs/
│   ├── ARCHITECTURE.md
│   ├── BUILD_AND_INSTALLATION.md
│   └── TROUBLESHOOTING.md
├── ios/
│   ├── project.yml                    # XcodeGen project specification (source of truth for Auric.xcodeproj)
│   ├── README.md
│   ├── scripts/
│   │   ├── build_clean_ipa.py         # Strict PKZIP 2.0 (minizip / Zip.swift safe) IPA builder & header auditor
│   │   ├── generate_icon.py           # Generates 1024x1024 AppIcon.png
│   │   ├── package_ipa.sh             # Clean unsigned IPA packager & strict archive verifier
│   │   └── verify_ios_project.py      # Static Swift, Info.plist & IPA pipeline integrity verifier
│   └── Auric/                         # === NATIVE iOS APPLICATION TARGET ("Auric") ===
│       ├── App/
│       │   ├── AuricApp.swift         # @main SwiftUI app entry point, root TabView, Mini Player
│       │   └── AppState.swift         # @Observable root state coordinator (library, playback, settings)
│       ├── Artwork/
│       │   ├── AnimatedArtworkView.swift  # MotionArtworkView (cover art + optional local .mp4/.mov/.gif loop)
│       │   └── ArtworkCache.swift     # Disk + memory downsampled artwork cache & palette extraction
│       ├── Audio/
│       │   ├── AudioDecoder.swift     # Native AVAudioFile / lossless decoder pipeline
│       │   ├── AudioPlayerEngine.swift# AVAudioEngine playback, gapless, crossfade, 6-band EQ, ReplayGain, Now Playing
│       │   └── SignalPath.swift       # Live audio format & bit-perfect signal path inspector model
│       ├── Library/
│       │   ├── FolderBookmarkManager.swift  # Security-scoped bookmarks for Files app / external drives
│       │   ├── LibraryScanner.swift   # Recursive audio folder scanner & incremental SQLite indexer
│       │   ├── M3UPlaylistCodec.swift # .m3u / .m3u8 import & export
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
│       │   ├── AppDatabase.swift      # GRDB SQLite database, migrations, FTS5 full-text search
│       │   └── Models.swift           # GRDB records (Track, Album, Artist, Playlist, Folder, Override)
│       ├── Resources/
│       │   ├── Info.plist             # Background audio mode, Files app sharing, FLAC UTType declarations
│       │   └── Assets.xcassets/
│       │       ├── AccentColor.colorset/
│       │       └── AppIcon.appiconset/
│       ├── UI/
│       │   ├── Components/
│       │   │   └── DesignSystem.swift # Apple Music Red theme, adaptive iOS 26 Liquid Glass modifiers, scrubber, volume, pickers
│       │   ├── Home/
│       │   │   └── HomeView.swift     # Music-first Home tab (Top Picks, Recently Played, Made for You, Favorites, Artists)
│       │   ├── Library/
│       │   │   ├── ArtistDetailView.swift   # Artist hero, Top Songs, Albums carousel
│       │   │   ├── LibraryView.swift        # Category list, Recently Added grid, Songs, Albums, Genres, Folders, TrackRowView, AlbumDetailView
│       │   │   ├── PlaylistsView.swift      # Standard & Smart Playlists list, creation, and detail screen
│       │   │   └── TrackInfoSheetView.swift # Song Info editor, audio specs, on-demand artwork/metadata lookup
│       │   ├── NowPlaying/
│       │   │   ├── LyricsView.swift         # Synced word-by-word & line-by-line Apple Music-style lyrics
│       │   │   ├── MiniPlayerView.swift     # Floating Liquid Glass capsule mini player with swipe gestures
│       │   │   ├── NowPlayingView.swift     # Full-screen Now Playing, artwork backdrop, transport, Playing Next queue, EQ sheet
│       │   │   └── SignalPathSheetView.swift# Concise Audio Quality / Signal Path sheet
│       │   ├── Search/
│       │   │   └── SearchView.swift         # Browse Categories cards, recent searches, scoped FTS5 search
│       │   └── Settings/
│       │       └── SettingsView.swift       # Essential settings only (Audio, Library, Appearance, About)
│       └── Utilities/
│           ├── AppLogger.swift        # OSLog categories
│           ├── Formatters.swift       # Duration, sample rate, file size, canonical sorting
│           ├── Haptics.swift          # UIKit tactile feedback wrappers
│           └── SafeBinaryReader.swift # Bounds-checked binary reader for FLAC parsing
├── scripts/
│   └── docs-server.mjs                # Zero-dependency Node server rendering PROJECT_STRUCTURE.md (NOT a web app)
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
- **Xcode Project Spec**: `ios/project.yml` (managed with **XcodeGen**; auto-includes all `.swift` files under `ios/Auric/`).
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
  1. **Home** — `UI/Home/HomeView.swift`
  2. **Library** — `UI/Library/LibraryView.swift`, `ArtistDetailView.swift`, `PlaylistsView.swift`, `TrackInfoSheetView.swift`
  3. **Search** — `UI/Search/SearchView.swift`
  4. **Settings** — `UI/Settings/SettingsView.swift`
- **Now Playing Experience**: `UI/NowPlaying/MiniPlayerView.swift`, `NowPlayingView.swift`, `LyricsView.swift`, `SignalPathSheetView.swift`, plus `Artwork/AnimatedArtworkView.swift`.

### Playback, Library, Persistence & Services
- **Audio Engine**: `Audio/AudioPlayerEngine.swift`, `Audio/AudioDecoder.swift`, `Audio/SignalPath.swift` (`AVAudioEngine`, gapless queue, crossfade, 6-band EQ, ReplayGain / Sound Check, Lock Screen / Control Center Now Playing).
- **Local Persistence**: `Persistence/AppDatabase.swift`, `Persistence/Models.swift` (on-device SQLite via GRDB with FTS5 search).
- **Library & Indexing**: `Library/LibraryScanner.swift`, `Library/FolderBookmarkManager.swift`, `Library/SmartPlaylistEvaluator.swift`, `Library/M3UPlaylistCodec.swift`.
- **Metadata & Artwork**: `Metadata/FLACParser.swift`, `Metadata/AVMetadataExtractor.swift`, `Metadata/AudioMetadataModels.swift`, `Artwork/ArtworkCache.swift`.
- **Lyrics & Optional Network Lookups** *(client-side only, no custom backend server)*:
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
- `.github/workflows/build-ios.yml` — Runs on `macos-15`, generates `Auric.xcodeproj`, resolves GRDB, archives an unsigned `Auric.ipa`, and publishes release artifacts.
- `.github/workflows/verify-ci.yml` — Runs `ios/scripts/generate_icon.py` and `ios/scripts/verify_ios_project.py` on Ubuntu for fast PR checks.

---

## 5. Clear Boundary: App Code vs. Tooling vs. Docs

| Area | Path | Purpose |
| :--- | :--- | :--- |
| **Native iOS App** | `ios/Auric/**` | **Primary product** — all SwiftUI views, audio engine, SQLite persistence, artwork, lyrics, and resources. |
| **iOS Project & Build Config** | `ios/project.yml`, `ios/scripts/**` | XcodeGen target spec, icon generator, and static verifier. |
| **CI / Automation** | `.github/workflows/**` | Automated macOS IPA builds and static checks. |
| **Backend Server** | *(None)* | Auric is an offline-first native iOS app; optional metadata/lyrics lookups call public APIs directly from the iOS client. |
| **Documentation** | `PROJECT_STRUCTURE.md`, `README.md`, `docs/**` | Architecture, build instructions, and project navigation. |
| **Workspace Docs Host** | `package.json`, `scripts/docs-server.mjs` | Zero-dependency Node script serving `PROJECT_STRUCTURE.md` on port 3000 so workspace runners (`bun install` / `npm run dev`) succeed without any web preview UI. |
