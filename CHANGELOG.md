# Changelog

All notable changes to **Auric** (`com.paidguy.auric` / `@paidguy/auric`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.0.0] - 2026-11-04

### Added
- **Unified Apple Music iOS HIG Design System**:
  - Complete application-wide Apple Music design language across both the native iOS Swift/SwiftUI app (`/ios/Auric`) and the interactive Web Audio Studio Companion (`/src`).
  - Default **Apple Music Red** (`#FA2D48`) signature accent alongside curated iOS accent tints (`Apple Music Pink`, `Hi-Res Gold`, `iOS System Blue`, `Spatial Indigo`, `Lossless Mint`, `Glacier Cyan`, `Pure Titanium`, `Studio Sage`).
  - Surface themes including **Apple Music Dark** (`#000000` / `#1C1C1E`), **Apple Music Light** (`#F2F2F7` / `#FFFFFF`), **True OLED Pitch Black**, **Midnight Sapphire**, and **Warm Analog Studio**.
  - Native iOS `.insetGrouped` rounded tables (`13px` continuous corners with hairline inset dividers) and `51×31px` iOS capsule switches.
- **Apple Music Now Playing Sheet**:
  - Multi-layered dynamic blurred album artwork mesh backdrop (`Dynamic Mesh`, `Frosted Glass`, `Deep Obsidian`, `True OLED`).
  - Physics-based spring-scaled floating cover art (`100%` playing vs `84%` paused) with horizontal swipe-to-skip and double-tap gesture actions.
  - Expanding pill touch scrubber with timestamp bookmarks, A–B section looping, and a centered `Hi-Res Lossless • 24-bit/96kHz FLAC` badge.
  - Real-time 3-node **Signal Path Inspector** (`Source File` → `Auric 64-Bit Acoustic Engine` → `CoreAudio / USB-C Lossless DAC`).
  - Borderless translucent transport controls, inline hardware volume slider, and Apple Music bottom 3-icon utility bar (`Lyrics`, `Audio DSP / Bit-Perfect`, `Playing Next`).
- **Apple Music Library, Search & Section Customisation**:
  - Customizable vertical Library category rows (`Playlists`, `Artists`, `Albums`, `Songs`, `Favorite Songs`, `Hi-Res Lossless`, `On My iPhone & Folders`) above a 2-column `Recently Added` square album grid.
  - Centered Apple Music Album Detail and Artist Detail drill-down screens with prominent `Play` and `Shuffle` capsule buttons.
  - Dedicated Apple Music `Search` tab with scope filtering (`All Library`, `Songs`, `Synced Lyrics`, `Hi-Res 96kHz+`) and 2-column Browse Category tiles.
  - Interactive `Edit Sections` modal allowing users to show, hide, reorder, and resize sections on both `Listen Now` and `Library`.
- **Audio DSP & Waterfall Providers**:
  - 6-band biquad parametric equalizer (`60 Hz`–`16 kHz`) with `-12 dB` to `+12 dB` preamp headroom and AutoEq headphone compensation profiles.
  - Ordered **Lyrics Provider Priority** and **Metadata & Artwork Priority** waterfall engines with live diagnostics and per-track `.lrc` / ID3 tag studio editors.
- **Public Non-Commercial Release Infrastructure**:
  - Standardized application identity under **paidguy** (`com.paidguy.auric` / `@paidguy/auric`).
  - Licensed under the **PolyForm Noncommercial License 1.0.0** (`LICENSE`) with complete third-party open-source attributions (`THIRD_PARTY_NOTICES.md`).
  - Added automated CI verification workflow (`.github/workflows/verify-ci.yml`), unsigned iOS `.ipa` release workflow (`.github/workflows/build-ios.yml`), and comprehensive technical documentation (`docs/`).
