# Auric — Bit-Perfect Hi-Res Lossless Music Player

[![License: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/License-PolyForm_Noncommercial_1.0.0-FA2D48?style=flat-square)](./LICENSE)
[![Bundle ID: com.paidguy.auric](https://img.shields.io/badge/Bundle_ID-com.paidguy.auric-1C1C1E?style=flat-square)](./ios/project.yml)
[![Platform: iOS 17.0+ | Web Audio](https://img.shields.io/badge/Platform-iOS_17.0%2B_%7C_Web_Audio-0A84FF?style=flat-square)](./docs/ARCHITECTURE.md)
[![Version: 1.0.0](https://img.shields.io/badge/Release-v1.0.0-30D158?style=flat-square)](./CHANGELOG.md)

**Auric** (`com.paidguy.auric` / `@paidguy/auric`) is a source-available, audiophile-grade offline music player engineered by **paidguy** around an authentic **Apple Music iOS Human Interface Guidelines (HIG)** design system.

It combines a native **Swift 5 + SwiftUI** iOS application (`/ios`) with an interactive **64-bit Web Audio DSP Studio Companion** (`/src`), delivering bit-perfect lossless playback, 6-band biquad parametric equalization, pure-Swift FLAC metadata/artwork extraction, a `GRDB.swift` SQLite WAL + FTS5 full-text library index, and a multi-provider synced lyrics & metadata waterfall engine.

---

## Non-Commercial Licensing Notice

> **Important**: Auric is **source-available software**, **not** OSI-approved open-source software.
>
> Copyright © 2026 **paidguy**. Licensed under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)** (`https://polyformproject.org/licenses/noncommercial/1.0.0`).
>
> - **Permitted**: Personal study, private entertainment, hobbyist sideloading, academic research, educational use, and non-commercial charitable use.
> - **Strictly Prohibited**: Any commercial use, paid App Store redistribution, commercial bundling, or for-profit corporate deployment without separate written authorization from **paidguy**.

---

## Core Capabilities

### 1. Apple Music iOS HIG Experience
- **Dynamic Blurred Artwork Mesh Backdrop**: Multi-layered album color extraction with configurable materials (`Dynamic Mesh`, `Frosted Glass`, `Deep Obsidian`, and `True OLED Pitch Black`).
- **Spring-Scaled Floating Cover Art**: Physics-driven cover scaling (`100%` playing vs `84%` paused) with deep ambient elevation, horizontal swipe-to-skip, and customizable double-tap actions.
- **Expanding Pill Scrubber & Lossless Telemetry**: Interactive touch scrubber with bookmark ticks, A–B section looping, and a centered `Hi-Res Lossless • 24-bit/96kHz FLAC` badge that opens the real-time 3-node **Signal Path Inspector**.
- **Apple Music Navigation & Library**: Translucent bottom tab bar (`Home`, `Library`, `Search`, `Settings`), floating glass mini-player pill, customizable vertical Library category rows (`Playlists`, `Artists`, `Albums`, `Songs`, `Favorite Songs`, `Hi-Res Lossless`, `On My iPhone & Folders`), and `Recently Added` 2-column square album grid.
- **Native iOS Inset Grouped Controls**: Authentic `.insetGrouped` tables (`13px` continuous corners with hairline inset dividers) and `51×31px` iOS capsule switches across all Settings screens.

### 2. Bit-Perfect & 64-Bit Acoustic Engine
- **Hardware Sample-Rate Switching (`ios/Auric/Audio`)**: Native `AVAudioEngine` + `AVAudioSession` sample-rate matching (`44.1 kHz` up to `192 kHz`) with zero-entitlement USB-C DAC compatibility.
- **Bit-Perfect Exclusive Bypass**: Hardware pass-through mode that bypasses all software EQ, preamp, and ReplayGain processing for `0.0 dBFS` bit-exact output.
- **6-Band Parametric Equalizer & AutoEq**: Interactive biquad filter cascade (`60 Hz`, `230 Hz`, `910 Hz`, `3.6 kHz`, `10 kHz`, `16 kHz`) with `-12 dB` to `+12 dB` preamp headroom and reference headphone compensation curves (`Sennheiser HD 650`, `HD 800 S`, `IE 600`, `Apple AirPods Max USB-C`, `AirPods Pro 2`, `HIFIMAN Sundara`, `Audeze LCD-X`).
- **Gapless Playback, Crossfade & ReplayGain**: Configurable `0–12s` equal-power crossfade, Track/Album ReplayGain normalization, stereo balance, stereo width (`50%–150%`), and binaural crossfeed.

### 3. Pure-Swift Lossless Parser & GRDB SQLite + FTS5 Library
- **Binary FLAC Parser (`FLACStreamInfoParser.swift`)**: Reads 34-byte `STREAMINFO` headers (exact sample rate, bit depth, total PCM samples), `VORBIS_COMMENT` tags (`TITLE`, `ARTIST`, `ALBUM`, `ISRC`, `REPLAYGAIN_*`, `LYRICS`), and `PICTURE` blocks without loading entire lossless files into RAM.
- **Security-Scoped Folder Indexing (`FolderScannerService.swift`)**: Recursively indexes external folders inside the iOS `Files` app or external USB-C drives and persists access via security-scoped bookmarks.
- **Instant Full-Text Search (`AppDatabase.swift`)**: `GRDB.swift` SQLite database in WAL mode with `tracks_fts` FTS5 prefix indexing across track titles, artists, albums, genres, codecs, and lyrics.

### 4. Synced Lyrics & Metadata Priority Waterfall
- **Multi-Source Lyrics Waterfall**: Prioritizes local sidecar `.ttml` (word-by-word) and `.lrc` (line/syllable) files alongside embedded tags (`USLT`/`SYLT`, `VORBIS_COMMENT`, `©lyr`), then falls back to ordered online providers (`Apple Music`, `Zarz-LRC`, `lrc.red`, `LRCLIB`, `BetterLyrics`, `LyricsPlus`, `Musixmatch`, `NetEase`).
- **Lyrics Studio**: Interactive word-by-word karaoke fill, optical depth-of-field blur on inactive lines, multi-person vocalist tags (`Lead`, `Duet`, `Harmony`), translations, romanized pronunciation, `.lrc` import/export, and per-track millisecond sync offset (`-2000 ms` to `+2000 ms`).
- **Metadata & High-Res Cover Waterfall**: Ordered metadata enrichment across `Deezer` (`1400×1400` cover art), `Apple Music / iTunes`, and `MusicBrainz + Cover Art Archive` with guarded duration/title/artist scoring.

---

## Repository Structure

This repository is strictly an **application-only** project (no marketing website or GitHub Pages deployment):

```text
Auric/
├── .github/
│   ├── ISSUE_TEMPLATE/             # Structured Bug Report & Feature Request templates
│   ├── PULL_REQUEST_TEMPLATE.md    # Pull Request verification checklist
│   └── workflows/
│       ├── build-ios.yml           # macOS XcodeGen + unsigned Release Auric.ipa packaging
│       └── verify-ci.yml           # Automated iOS static verifier + TypeScript/Vite CI
├── docs/
│   ├── ARCHITECTURE.md             # Audio DSP, FLAC parser, GRDB FTS5 & UI architecture
│   ├── BUILD_AND_INSTALLATION.md   # XcodeGen, GitHub Actions IPA & sideloading guide
│   └── TROUBLESHOOTING.md          # DAC routing, sideloading & build diagnostics
├── ios/                            # Native iOS 17.0+ Swift 5 & SwiftUI Application
│   ├── Auric/
│   │   ├── App/                    # App entry point, AppState & RootTabView
│   │   ├── Artwork/                # Two-tier ArtworkCache & K-Means dominant color extractor
│   │   ├── Audio/                  # AudioPlayerEngine, 6-band EQ & NowPlayingBridge
│   │   ├── Library/                # FolderScannerService & SmartPlaylistEvaluator
│   │   ├── Lyrics/                 # LRCParser, TTMLParser & LyricsProvider waterfall
│   │   ├── Metadata/               # FLACStreamInfoParser, MetadataExtractor & MusicBrainzService
│   │   ├── Persistence/            # GRDB AppDatabase (WAL + FTS5) & Record models
│   │   ├── Resources/              # Info.plist & Assets.xcassets (1024x1024 RGB AppIcon)
│   │   ├── UI/                     # Apple Music HIG SwiftUI Views (Home, Library, Player, Settings)
│   │   └── Utilities/              # AppLogger (com.paidguy.auric), Haptics & Formatters
│   ├── project.yml                 # XcodeGen specification (Bundle ID: com.paidguy.auric)
│   └── scripts/
│       ├── generate_icon.py        # Zero-dependency stdlib 1024x1024 24-bit RGB PNG generator
│       └── verify_ios_project.py   # Static Swift delimiter, symbol, AppIcon & Bundle ID verifier
├── src/                            # Interactive Web Audio 64-Bit DSP Studio Companion
│   ├── audio/                      # Web Audio API 6-band biquad EQ & gapless engine
│   ├── components/                 # Apple Music iOS HIG React/TypeScript components
│   ├── data/                       # Reference lossless library, EQ presets & AutoEq curves
│   ├── services/                   # Live LRCLIB, iTunes & MusicBrainz waterfall client
│   └── types/                      # Strict TypeScript domain models
├── CHANGELOG.md                    # Release history
├── CODE_OF_CONDUCT.md              # Contributor Covenant v2.1
├── CONTRIBUTING.md                 # Developer workflow & non-commercial contribution terms
├── LICENSE                         # PolyForm Noncommercial License 1.0.0
├── SECURITY.md                     # Security policy & vulnerability disclosure
├── THIRD_PARTY_NOTICES.md          # Complete third-party license attributions
└── package.json                    # @paidguy/auric build & verification scripts
```

---

## Quick Start

### 1. Run Full Project Verification (iOS + Studio Companion)

Prerequisites: **Node.js 20+** and **Python 3.10+**.

```bash
npm install
npm run verify
```

`npm run verify` executes:
1. `tsc --noEmit` — Full TypeScript type verification across `/src`.
2. `vite build` — Production bundle compilation verification.
3. `python3 ios/scripts/verify_ios_project.py` — Audits all 39 Swift source files in `/ios/Auric`, verifies the `1024×1024` 8-bit RGB `AppIcon.png`, and confirms `com.paidguy.auric` in `ios/project.yml`.

### 2. Launch the Interactive Studio Companion Locally

```bash
npm run dev
```

Open `http://localhost:3000` to interact with the Apple Music HIG interface, test the 6-band parametric EQ, inspect the 3-node Bit-Perfect Signal Path, import local `.flac`/`.wav`/`.m4a`/`.mp3` files from your computer, and run live LRCLIB / iTunes / MusicBrainz waterfall lookups.

### 3. Build or Sideload the Native iOS App (`com.paidguy.auric`)

- **Automated GitHub Actions Build (No Mac Required)**: Push to `main` or trigger the **Build iOS IPA** workflow in GitHub Actions to produce an unsigned `Auric.ipa` artifact ready for **AltStore**, **SideStore**, or **Sideloadly** with any free Apple ID.
- **Local Xcode 16+ Build on macOS**:
  ```bash
  python3 ios/scripts/generate_icon.py
  python3 ios/scripts/verify_ios_project.py
  cd ios && xcodegen generate
  open Auric.xcodeproj
  ```
- See **[docs/BUILD_AND_INSTALLATION.md](./docs/BUILD_AND_INSTALLATION.md)** for full build, signing, and sideloading instructions.

---

## Documentation Index

- **[Architecture & Technical Decisions](./docs/ARCHITECTURE.md)**
- **[Build, Sideloading & Installation Guide](./docs/BUILD_AND_INSTALLATION.md)**
- **[Troubleshooting & FAQ](./docs/TROUBLESHOOTING.md)**
- **[Contributing Guidelines](./CONTRIBUTING.md)**
- **[Security Policy](./SECURITY.md)**
- **[Third-Party Open-Source Notices](./THIRD_PARTY_NOTICES.md)**
- **[Changelog](./CHANGELOG.md)**

---

## Identity & Attribution

- **Application Name**: Auric
- **Author & Maintainer**: `paidguy`
- **iOS Bundle Identifier**: `com.paidguy.auric`
- **Package Name**: `@paidguy/auric`
- **License**: [PolyForm Noncommercial License 1.0.0](./LICENSE) — Commercial use is strictly prohibited.
