# Contributing to Auric

Thank you for your interest in contributing to **Auric** (`com.paidguy.auric`), maintained by **paidguy**.

Before submitting an issue or pull request, please read these guidelines carefully—especially the **Non-Commercial Licensing Agreement** and **Native iOS Architecture & Design Standards**.

---

## 1. Non-Commercial Licensing & Contributor Agreement

Auric is distributed under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)**. It is a **source-available, non-commercial project**.

By submitting a pull request or contribution to this repository, you agree that:
1. Your contribution is your original work (or you have the legal right to submit it).
2. You grant **paidguy** and all recipients of Auric a perpetual, worldwide, royalty-free copyright and patent license to use, modify, and distribute your contribution under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)** as part of Auric.
3. You will **not** introduce third-party code licensed under incompatible copyleft licenses (such as GPLv2/GPLv3/AGPL) or proprietary commercial SDKs that require API secrets or paid subscriptions.

---

## 2. Project Scope & Design Philosophy

1. **Native iOS Application Repository**: Auric is a native Swift & SwiftUI iOS application (`/ios/Auric`). Do not add web marketing pages, telemetry trackers, or analytics SDKs.
2. **Apple Music iOS HIG & Liquid Glass Design System**:
   - Every view, sheet, list row, context menu, and control must adhere to Apple’s iOS Human Interface Guidelines and Apple Music’s visual language.
   - Use adaptive iOS 26 Liquid Glass modifiers (`.auricGlassCard()`, `.auricGlassCapsule()`) and `.insetGrouped` lists with clean typographic hierarchy.
   - Maintain the signature Apple Music Red (`#FA243C`) and Hi-Res Gold (`#F5B731`) palette across System, Light, and Dark appearances.
3. **Offline-First & Zero Required Secrets**:
   - All core playback, DSP, FLAC/AVFoundation tag parsing, sorting, playlists, and SQLite FTS5 indexing must work 100% offline.
   - Optional online lookups (`LRCLIB`, `Apple iTunes Search`, `MusicBrainz`, `Cover Art Archive`) must remain strictly client-side and use unauthenticated public endpoints with a compliant `User-Agent` header (`Auric/1.0.0 (https://github.com/paidguy/auric; com.paidguy.auric)`).

---

## 3. Development Setup & Verification

### Prerequisites
- **Python** `3.10` or newer (standard library only; no external `pip` packages required)
- *(macOS for Xcode builds)* **macOS 14.5+**, **Xcode 16.0+** (or **Xcode 26+**), and **XcodeGen** (`brew install xcodegen`)

### Running Local Verification
Before opening any pull request, run the verification scripts from the repository root:

```bash
python3 ios/scripts/generate_icon.py
python3 ios/scripts/verify_ios_project.py
```

This verifies:
- `AppIcon.png` is a valid `1024×1024` 8-bit RGB PNG without an alpha channel.
- All Swift source files in `ios/Auric` have balanced delimiters, zero duplicate top-level types or methods, and no deprecated API patterns.
- `ios/project.yml` and `ios/Auric/Resources/Info.plist` preserve `com.paidguy.auric` and clean IPA packaging rules.

---

## 4. Coding Standards (`/ios/Auric`)

- **Language & Concurrency**: Swift 5.0+ with structured concurrency (`async`/`await`, `actor` isolation for `ArtworkCache`, `LyricsProvider`, `LibraryScanner`, `M3UPlaylistCodec`, and `MusicBrainzService`, `@MainActor` for `AppState` and `AudioPlayerEngine`).
- **Zero Paid Entitlements**: Do not add capabilities to `ios/project.yml` or `Info.plist` that require a paid Apple Developer Program account (e.g., iCloud containers, Push Notifications, or App Groups) so users can always sideload `Auric.ipa` with a free Apple ID.
- **Bundle Identifier**: Always maintain `com.paidguy.auric` (`bundleIdPrefix: com.paidguy`).
- **Haptic Feedback**: Route tactile feedback through `Haptics` (`ios/Auric/Utilities/Haptics.swift`) so the user's global **Haptic Feedback** toggle in **Settings › App Interface** is respected everywhere.

---

## 5. Pull Request Process

1. Fork the repository and create a descriptive feature or bugfix branch (`fix/flac-vorbis-comment-padding` or `feat/playlist-batch-export`).
2. Make focused, atomic commits with clear commit messages following Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `chore:`).
3. Run `python3 ios/scripts/verify_ios_project.py` (and build in Xcode on macOS) and ensure all checks pass with zero warnings or errors.
4. Complete the Pull Request template (`.github/PULL_REQUEST_TEMPLATE.md`) when opening your PR.
