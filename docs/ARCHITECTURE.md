# Auric — Architecture & Technical Reference

This document details the internal architecture, subsystems, data flow, and technical decisions behind **Auric** (`com.paidguy.auric`), a native **Swift & SwiftUI** lossless music player for iOS (`iOS 17.0+` / `iOS 26`).

---

## 1. High-Level System Overview

Auric is engineered as an **offline-first, audiophile-grade native iOS application** (`/ios/Auric`, 36 Swift files):

- **UI & State Layer**: Built with **SwiftUI** and Swift's `@Observable` macro (`AppState.swift`), targeting **iOS 17.0+** with compile-time adaptive **iOS 26 Liquid Glass** (`#if compiler(>=6.2)` / `if #available(iOS 26.0, *)`) surfaces.
- **Acoustic Engine**: Powered by **CoreAudio / `AVAudioEngine`** (`AudioPlayerEngine.swift`, `AudioDecoder.swift`, `SignalPath.swift`) for bit-perfect hardware sample-rate switching, dual-player gapless pre-scheduling, equal-power crossfading, ReplayGain normalization, and 6-band biquad parametric equalization.
- **Persistence & Search**: Powered by **`GRDB.swift` (`v6.29.3`)** (`AppDatabase.swift`, `Models.swift`) running a concurrent SQLite Write-Ahead Logging (WAL) database with **FTS5** full-text prefix search (`tracks_fts`).

---

## 2. Audio Engine & Signal Path Architecture (`ios/Auric/Audio/`)

```text
[Local Audio File (FLAC / ALAC / WAV / AIFF / M4A / AAC / MP3)]
       │
       ▼
[AudioDecoder (AVAudioFile PCM Decoder)]
       │
       ├──► (Bit-Perfect Mode == ON) ──► [Bypass EQ (0.0 dB) + Lock Unity Gain (1.0x)]
       │                                  + Request Native Hardware Sample Rate via
       │                                    AVAudioSession.setPreferredSampleRate()
       │
       └──► (Bit-Perfect Mode == OFF) ─► [ReplayGain / Preamp Gain Stage]
                                                │
                                                ▼
                                         [AVAudioUnitEQ (6-Band Parametric Biquad)]
                                         (60 Hz, 230 Hz, 910 Hz, 3.6 kHz, 10 kHz, 16 kHz)
                                                │
                                                ▼
                                    [AVAudioEngine.mainMixerNode]
                                                │
                                                ▼
                              [Hardware Output / USB-C DAC / AirPlay]
```

- **Gapless Pre-Scheduling**: `AudioPlayerEngine` maintains an `activePlayer` (`AVAudioPlayerNode`) and a pre-buffered `nextPlayer` (`AVAudioPlayerNode`). When `gaplessEnabled` is active, the next track in the playback queue is opened and scheduled on `nextPlayer` ahead of track completion so transitions occur with zero buffer underruns.
- **Bit-Perfect Hardware Lock**: When `bitPerfectMode` is enabled, `AudioPlayerEngine`:
  1. Calls `AVAudioSession.sharedInstance().setPreferredSampleRate(fileSampleRate)` so external USB-C DACs switch to the source file’s native sample rate (`44.1 kHz`, `48 kHz`, `88.2 kHz`, `96 kHz`, or `192 kHz`).
  2. Sets `eqNode.bypass = true`, disables crossfading, and locks `activePlayer.volume = 1.0` (`0.0 dBFS`).
- **Transparent Signal Path Verification**: `SignalPath.swift` inspects the live `AVAudioSession.sharedInstance().sampleRate`, active output port (`usbAudio`, `headphones`, `bluetoothA2DP`, `airPlay`, `builtInSpeaker`), and DSP bypass state to compute a deterministic 3-stage status (`Bit-Perfect Lossless`, `Lossless PCM`, or `Modified / Resampled`).

---

## 3. Pure-Swift Binary FLAC Parser & Metadata Pipeline (`ios/Auric/Metadata/`)

Because `AVAsset` on iOS does not expose raw FLAC `STREAMINFO` bit depth or `VORBIS_COMMENT` ReplayGain/ISRC fields reliably, Auric includes a zero-dependency binary FLAC parser (`FLACParser.swift` + `SafeBinaryReader.swift`):

1. **Magic Header Verification**: Validates the first 4 bytes (`0x66 0x4C 0x61 0x43` / `"fLaC"`).
2. **Block Iteration**: Reads the 4-byte metadata block header (`isLastBlock` bit, 7-bit `blockType`, and 24-bit big-endian `blockLength`):
   - **Block Type 0 (`STREAMINFO`, 34 bytes)**: Bit-unpacks the 20-bit sample rate, 3-bit channel count, 5-bit bits-per-sample (`16`/`24`/`32`-bit), and 36-bit total sample count to compute exact track duration.
   - **Block Type 4 (`VORBIS_COMMENT`)**: Parses little-endian UTF-8 `KEY=VALUE` pairs (`TITLE`, `ARTIST`, `ALBUM`, `ALBUMARTIST`, `GENRE`, `DATE`, `TRACKNUMBER`, `DISCNUMBER`, `ISRC`, `REPLAYGAIN_TRACK_GAIN`, `REPLAYGAIN_ALBUM_GAIN`, `LYRICS`).
   - **Block Type 6 (`PICTURE`)**: Extracts embedded front-cover JPEG/PNG binary data directly into `ArtworkCache`.
3. **Bounds-Checked Memory Footprint**: `SafeBinaryReader` enforces strict offset and slice checks and skips over unparsed padding or seektable blocks without reading multi-hundred-megabyte audio frames into memory during indexing.

---

## 4. Database, Migrations & Full-Text Search (`ios/Auric/Persistence/`)

Auric uses **`GRDB.swift`** (`DatabaseWriter` in Write-Ahead Logging mode) for concurrent background indexing and non-blocking UI reads:

- **Schema Migrations**:
  - `v1_initial`: Creates `watched_folders`, `tracks`, `tracks_fts` (`FTS5`), `playlists`, `playlist_tracks`, `smart_playlists`, `lyrics_cache`, and `track_overrides`.
  - `v2_track_overrides_indexes`: Adds composite indexes for fast sorting and lookup.
  - `v3_playlist_sort_order`: Adds `sortOrder` to `playlists` for persistent custom drag-and-drop playlist ordering.
- **`tracks` & `track_overrides` Tables**: Stores canonical file metadata, folder bookmark keys, audio specifications (`sampleRate`, `bitDepth`, `bitrateKbps`, `codec`, `channelCount`, `fileSizeBytes`), ReplayGain values, and non-destructive user tag overrides (`title`, `artist`, `album`, `albumArtist`, `genre`, `year`, `trackNumber`, `discNumber`, `artworkKey`).
- **`tracks_fts` Virtual Table (`FTS5`)**: Synchronized via SQLite triggers. Supports instant prefix matching (`FTS5Pattern(matchingAllPrefixesIn:)`) across titles, artists, albums, and genres.
- **Playlists & Smart Playlists**:
  - `playlists` & `playlist_tracks`: Ordered manual playlists with `.m3u` / `.m3u8` import and export (`M3UPlaylistCodec.swift`) and non-destructive inside-playlist view sorting.
  - `SmartPlaylistEvaluator.swift`: Evaluates dynamic rule sets (`isLossless == true`, `isHiRes == true`, `isFavorite == true`, `playCount >= N`, etc.) directly against the indexed library.

---

## 5. Local-First Synced Lyrics & Optional Metadata Lookup

1. **Synced Lyrics Resolution (`ios/Auric/Lyrics/`)**:
   - **Tier 1**: Local sidecar `.ttml` (Apple Music syllable/word-synced XML timestamps parsed by `TTMLParser.swift`).
   - **Tier 2**: Local sidecar `.lrc` (Standard `[mm:ss.xx]` line timestamps and Enhanced `<mm:ss.xx>` word timestamps parsed by `LRCParser.swift`).
   - **Tier 3**: Embedded audio tag lyrics (`VORBIS_COMMENT` `LYRICS` / ID3 `USLT` / M4A `©lyr`) and cached SQLite lyrics (`lyrics_cache`).
   - **Tier 4**: Automatic online fallback to `LRCLIB` (`https://lrclib.net/api`) with duration matching and local SQLite caching (`LyricsProvider.swift`).
2. **On-Demand Metadata & Artwork Lookup (`ios/Auric/Metadata/MusicBrainzService.swift`)**:
   - Accessible from the **Song Info (`TrackInfoSheetView`)** editor to search and apply high-resolution cover art and release tags from Apple iTunes Search, MusicBrainz, and Cover Art Archive.

---

## 6. Apple Music-Inspired SwiftUI Layer (`ios/Auric/UI/`)

- **Design Tokens (`DesignSystem.swift`)**:
  - Signature **Apple Music Red** (`#FA243C`) and **Hi-Res Gold** (`#F5B731`) accents with adaptive System, Light, and Dark appearances.
  - Compile-time adaptive iOS 26 Liquid Glass modifiers (`.auricGlassCard()`, `.auricGlassCapsule()`) with ultra-thin material fallbacks on iOS 17 and iOS 18.
- **Now Playing Experience (`NowPlayingView.swift`)**:
  - Supports 3 user-selectable cover presentations (**Immersive Full-Bleed**, **Floating Studio Card**, **Minimal Framed**) configurable under **Settings › App Interface**.
  - Dynamic multi-stop blurred artwork backdrop (`DynamicArtworkBackdropView`) driven by `ArtworkCache` K-Means palette extraction.
  - Inline transitions between the main cover view, auto-scrolling word/line-synced **LyricsView**, and the **Playing Next** queue.
- **Universal Sorting & Organisation (`LibraryView.swift` & `PlaylistsView.swift`)**:
  - Persistent ascending/descending sort menus across **Songs**, **Albums**, **Artists**, **Playlists**, **Inside-Playlist tracks** (7 sort modes + manual drag-and-drop), **Favorites**, **Genres**, and **Watched Folders**.
