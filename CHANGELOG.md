# Changelog

All notable changes to **Auric** (`com.paidguy.auric`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.0.0] - 2026-11-28

### Added
- **Apple Music-Grade Native iOS Now Playing Experience (`ios/Auric/UI/NowPlaying/`)**:
  - Full-screen SwiftUI Now Playing sheet (`NowPlayingView.swift`) with dynamic multi-stop album artwork backdrop (`DynamicArtworkBackdropView`) derived via K-Means palette extraction (`ArtworkCache.swift`).
  - Three selectable cover styles (**Immersive Full-Bleed**, **Floating Studio Card**, **Minimal Framed**) with spring-animated playing/paused scale physics, horizontal swipe-to-skip with directional haptic feedback, and optional local `.mp4` / `.mov` / `.gif` motion cover support (`AnimatedArtworkView.swift`).
  - Interactive expanding touch scrubber (`CustomInteractiveScrubber`) with elapsed/remaining timestamps and a centered audio quality badge opening the live 3-stage **Signal Path Inspector** (`SignalPathSheetView.swift`).
  - Inline hardware volume slider (`SystemVolumeSlider`), AirPlay route picker (`AirPlayRoutePickerButton`), and seamless bottom-bar transitions between the cover stage, word/line-synced **Lyrics** (`LyricsView.swift`), and the **Playing Next** queue (with Shuffle, Repeat All/One, Autoplay infinity toggle, drag-to-reorder, and swipe-to-remove).
  - Floating Liquid Glass capsule mini player (`MiniPlayerView.swift`) with native iOS 26 `.tabViewBottomAccessory` integration and horizontal swipe-to-skip gestures.
- **Universal Music Organisation & Non-Destructive Sorting (`ios/Auric/UI/Library/`)**:
  - Persistent ascending/descending sort menus across **Songs** (Title, Artist, Album, Recently Added, Recently Played, Duration), **Albums** (Title, Artist, Release Year, Recently Added), **Artists** (Name, Song Count, Recently Added), **Playlists** (Custom Order persisted via SQLite migration `v3_playlist_sort_order`, Playlist Name, Date Created, Recently Updated), **Favorites**, **Genres**, and **Watched Folders**.
  - Non-destructive **Inside-Playlist Sorting** supporting 7 sort modes (**Custom / Manual Order**, **Title**, **Artist**, **Album**, **Duration**, **Date Added**, **Track Number**) while preserving manual drag-and-drop track sequence.
- **App Interface & Customisation (`ios/Auric/UI/Settings/SettingsView.swift`)**:
  - Dedicated **App Interface** settings section with **Appearance** switcher (`System`, `Light`, `Dark`), interactive visual preview cards for **Now Playing Cover Style**, global **Haptic Feedback** toggle (`Haptics.swift`), **Animated Motion Covers** toggle, **Lossless Format Badges** toggle, and customizable **Home Screen Sections**.
- **64-Bit CoreAudio / `AVAudioEngine` Playback Pipeline (`ios/Auric/Audio/`)**:
  - Native decoding for `.flac`, `.alac`, `.m4a`, `.wav`, `.aiff`, `.aac`, and `.mp3` up to **32-bit / 192 kHz**.
  - **Bit-Perfect DAC Mode** bypassing software DSP (`0.0 dBFS`) and requesting hardware sample-rate switching via `AVAudioSession.setPreferredSampleRate`.
  - Dual-player gapless pre-scheduling, configurable equal-power crossfade (`1–12 s`), ReplayGain (`Off`, `Track Gain`, `Album Gain`) with adjustable preamp, and a 6-band biquad Parametric Equalizer (`60 Hz` – `16 kHz`) with 11 presets.
- **Offline SQLite Library, Binary FLAC Parser & Synced Lyrics**:
  - Concurrent `GRDB.swift` (`v6.29.3`) SQLite WAL database (`AppDatabase.swift`) with `FTS5` full-text prefix search (`tracks_fts`), non-destructive tag override editor (`TrackInfoSheetView.swift`), `.m3u` / `.m3u8` import/export (`M3UPlaylistCodec.swift`), and dynamic **Smart Playlists** (`SmartPlaylistEvaluator.swift`).
  - Zero-dependency pure-Swift binary FLAC parser (`FLACParser.swift` & `SafeBinaryReader.swift`) reading `STREAMINFO`, `VORBIS_COMMENT`, and embedded `PICTURE` blocks.
  - Local-first synced lyrics resolver (`LyricsProvider.swift`) supporting Apple Music word-synced `.ttml` (`TTMLParser.swift`), synced/enhanced `.lrc` (`LRCParser.swift`), embedded tags, and automatic `LRCLIB` fallback.
- **CI/CD & Public Release Pipeline**:
  - Strict PKZIP 2.0 unsigned `.ipa` packager (`build_clean_ipa.py`, `package_ipa.sh`) verified in GitHub Actions against live `marmelroy/Zip` v2.1.2 (`verify_with_marmelroy_zip.sh`) with automated release pruning.
