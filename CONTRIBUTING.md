# Contributing to Auric

Thank you for your interest in contributing to **Auric** (`com.paidguy.auric` / `@paidguy/auric`), maintained by **paidguy**.

Before submitting an issue or pull request, please read these guidelines carefully—especially the **Non-Commercial Licensing Agreement** and **Design System Standards**.

---

## 1. Non-Commercial Licensing & Contributor Agreement

Auric is distributed under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)**. It is a **source-available, non-commercial project**, not an OSI-approved permissive open-source project.

By submitting a pull request or contribution to this repository, you agree that:
1. Your contribution is your original work (or you have the legal right to submit it).
2. You grant **paidguy** and all recipients of Auric a perpetual, worldwide, royalty-free copyright and patent license to use, modify, and distribute your contribution under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)** as part of Auric.
3. You will **not** introduce third-party code licensed under incompatible copyleft licenses (such as GPLv2/GPLv3/AGPL) or proprietary commercial SDKs that require API secrets or paid subscriptions.

---

## 2. Project Scope & Design Philosophy

1. **App-Only Repository**: Auric is strictly an application repository (`/ios` native Swift/SwiftUI app and `/src` interactive Web Audio Studio Companion). Do not add marketing landing pages, promotional websites, telemetry trackers, or GitHub Pages deployment workflows.
2. **Unified Apple Music iOS HIG Design System**:
   - Every view, sheet, list row, and control must adhere to Apple’s iOS Human Interface Guidelines and Apple Music’s visual language.
   - Use `.insetGrouped` rounded tables (`13px` continuous corner radius with hairline inset dividers) and native iOS capsule switches (`51×31px` track with `27px` circular white thumb).
   - Default to Apple Music Red (`#FA2D48`) and Apple Music Dark (`#000000` / `#1C1C1E`) / Light (`#F2F2F7` / `#FFFFFF`) surfaces.
3. **Offline-First & Zero Required Secrets**:
   - All core playback, DSP, FLAC/ID3 parsing, and SQLite FTS5 indexing must work 100% offline.
   - Optional online lookups (LRCLIB, iTunes Search, MusicBrainz) must remain strictly opt-in and use unauthenticated public endpoints with a compliant `User-Agent` header (`Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)`).

---

## 3. Development Setup & Verification

### Prerequisites
- **Node.js** `20.x` or newer
- **Python** `3.10` or newer (standard library only; no external `pip` packages required)
- *(Optional, macOS only)* **Xcode 16.0+** and **XcodeGen** (`brew install xcodegen`)

### Running Local Verification
Before opening any pull request, run the full verification suite from the repository root:

```bash
npm install
npm run verify
```

This single command runs:
- `npm run lint` (`tsc --noEmit`) — Verifies zero TypeScript errors across `/src`.
- `npm run build` (`vite build`) — Verifies a clean production build.
- `npm run verify:ios` (`python3 ios/scripts/verify_ios_project.py`) — Audits all Swift files in `/ios/Auric` for balanced delimiters and forbidden deprecated APIs, verifies the `1024×1024` 8-bit RGB `AppIcon.png`, and checks that `ios/project.yml` uses `com.paidguy.auric`.

---

## 4. Coding Standards

### Native iOS (`/ios/Auric`)
- **Language & Concurrency**: Swift 5.0+ with structured concurrency (`async`/`await`, `actor` isolation for `AppDatabase`, `ArtworkCache`, `MusicBrainzService`, and `DefaultLyricsManager`, `@MainActor` for `AppState` and `AudioPlayerEngine`).
- **Zero Paid Entitlements**: Do not add capabilities to `project.yml` or `Info.plist` that require a paid Apple Developer Program account (e.g., iCloud containers, Push Notifications, or App Groups) so users can always sideload `Auric.ipa` with a free Apple ID.
- **Bundle Identifier**: Always maintain `com.paidguy.auric` (`bundleIdPrefix: com.paidguy`).

### Interactive Web Audio Studio (`/src`)
- **TypeScript**: Strict typing (`src/types/auric.ts`). Avoid `any`.
- **Styling**: Tailwind CSS v4 (`@import "tailwindcss";` in `src/index.css`) paired with `AppleDesignSystem` primitives (`MornyeCardGroup`, `MornyeRow`, `MornyeSwitch`).

---

## 5. Pull Request Process

1. Fork the repository and create a descriptive feature or bugfix branch (`fix/flac-vorbis-comment-padding` or `feat/autoeq-curve-import`).
2. Make focused, atomic commits with clear commit messages following Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `chore:`).
3. Run `npm run verify` and ensure all checks pass with zero warnings or errors.
4. Complete the Pull Request template (`.github/PULL_REQUEST_TEMPLATE.md`) when opening your PR.
