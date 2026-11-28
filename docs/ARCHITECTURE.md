# Auric — Architecture & Technical Reference

This document details the internal architecture, subsystems, data flow, and technical decisions behind **Auric** (`com.paidguy.auric` / `@paidguy/auric`).

---

## 1. High-Level System Overview

Auric is engineered as an **offline-first, audiophile-grade music player** with two synchronized runtime targets sharing the same domain models, Apple Music iOS HIG design language, and acoustic DSP specifications:

1. **Native iOS Application (`/ios/Auric`)**:
   - Written in **Swift 5.0+** and **SwiftUI** targeting **iOS 17.0+**.
   - Powered by **CoreAudio / `AVAudioEngine`** for bit-perfect hardware sample-rate switching and 6-band biquad parametric equalization, and **`GRDB.swift` (`v6.29.3`)** for a concurrent SQLite Write-Ahead Logging (WAL) database with FTS5 full-text search.
2. **Interactive Web Audio Studio Companion (`/src`)**:
   - Written in **TypeScript 7 + React 19 + Tailwind CSS v4** running on **Vite**.
   - Powered by a **64-bit Web Audio API DSP graph** (`AuricAudioEngine` in `src/audio/AuricAudioEngine.ts`) with real-time `AnalyserNode` FFT telemetry, 6-band biquad parametric EQ, stereo balance/width/crossfeed processing, local file ingestion (`File` API), and live HTTPS waterfall lookups against `LRCLIB`, `iTunes Search API`, and `MusicBrainz`.

---

## 2. Audio Engine & Signal Path Architecture

### 2.1 Native iOS Audio Engine (`ios/Auric/Audio/AudioPlayerEngine.swift`)

```text
[Local Audio File (FLAC / ALAC / WAV / AIFF / MP3 / AAC)]
       │
       ▼
[AVAudioFile PCM Decoder]
       │
       ├──► (Bit-Perfect Mode == ON) ──► [Bypass EQ (0.0 dB) + Preamp (1.0x)]
       │                                  + Request Hardware Sample Rate via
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
  2. Sets `eqNode.bypass = true` and locks `activePlayer.volume = 1.0` (`0.0 dBFS`).
- **Transparent Signal Path Verification**: `SignalPath.swift` inspects the live `AVAudioSession.sharedInstance().sampleRate`, active output port (`usbAudio`, `headphones`, `bluetoothA2DP`, `airPlay`, `builtInSpeaker`), and DSP bypass state to compute a deterministic 3-node status (`Bit-Perfect Lossless`, `Lossless PCM`, or `Modified / Resampled`).

### 2.2 Web Audio 64-Bit DSP Engine (`src/audio/AuricAudioEngine.ts`)

- Implements a dual-source Web Audio graph (supporting both uploaded local audio files via `HTMLMediaElement` / `AudioBuffer` and a multi-harmonic acoustic reference synthesizer for instant zero-configuration testing).
- Chains a 6-band biquad filter cascade (`lowshelf` at `60 Hz`, `peaking` at `230 Hz`, `910 Hz`, `3.6 kHz`, `10 kHz`, and `highshelf` at `16 kHz`) with AutoEq headphone compensation summation, ReplayGain attenuation, stereo panner (`StereoPannerNode`), and a 2048-point FFT `AnalyserNode`.

---

## 3. Pure-Swift Binary FLAC Parser & Metadata Pipeline (`ios/Auric/Metadata`)

Because `AVAsset` on iOS does not expose raw FLAC `STREAMINFO` bit depth or `VORBIS_COMMENT` ReplayGain/ISRC fields reliably, Auric includes a zero-dependency binary FLAC parser (`FLACStreamInfoParser.swift`):

1. **Magic Header Verification**: Validates the first 4 bytes (`0x66 0x4C 0x61 0x43` / `"fLaC"`).
2. **Block Iteration**: Reads the 4-byte metadata block header (`isLastBlock` bit, 7-bit `blockType`, and 24-bit big-endian `blockLength`):
   - **Block Type 0 (`STREAMINFO`, 34 bytes)**: Bit-unpacks the 20-bit sample rate, 3-bit channel count, 5-bit bits-per-sample (`16`/`24`/`32`-bit), and 36-bit total sample count to compute exact track duration.
   - **Block Type 4 (`VORBIS_COMMENT`)**: Parses little-endian UTF-8 `KEY=VALUE` pairs (`TITLE`, `ARTIST`, `ALBUM`, `ALBUMARTIST`, `GENRE`, `DATE`, `TRACKNUMBER`, `DISCNUMBER`, `ISRC`, `REPLAYGAIN_TRACK_GAIN`, `LYRICS`).
   - **Block Type 6 (`PICTURE`)**: Extracts embedded front-cover JPEG/PNG binary data directly into `ArtworkCache`.
3. **Streamed Memory Footprint**: Uses `FileHandle` seeks to skip over unparsed padding or seektable blocks and never reads the multi-hundred-megabyte audio frame payload into memory during library indexing.

---

## 4. Database & Full-Text Search Architecture (`ios/Auric/Persistence`)

Auric uses **`GRDB.swift`** (`DatabasePool` in Write-Ahead Logging mode) for concurrent background indexing and non-blocking UI reads:

- **`tracks` Table**: Stores canonical file metadata, folder foreign keys, audio telemetry (`sampleRate`, `bitDepth`, `bitrateKbps`, `codec`, `fileSizeBytes`), and user overrides (`customTitle`, `customArtist`, `customAlbum`, `isFavorite`, `playCount`).
- **`tracks_fts` Virtual Table (`FTS5`)**: Synchronized via SQLite `AFTER INSERT`, `AFTER UPDATE`, and `AFTER DELETE` triggers. Supports instant prefix matching (`FTS5Pattern(matchingAllPrefixesIn:)`) across titles, artists, albums, genres, and codecs.
- **Playlists & Smart Playlists**:
  - `playlists` & `playlist_tracks`: Ordered manual playlists with `.m3u` / `.m3u8` import and export (`M3UPlaylistService.swift`).
  - `SmartPlaylistEvaluator.swift`: Evaluates dynamic rule sets (`codec == FLAC`, `sampleRate >= 88200`, `isFavorite == true`, `playCount >= N`, etc.) directly against the indexed library.

---

## 5. Multi-Provider Lyrics & Metadata Waterfall Engine

Both `/ios/Auric` and `/src` implement a deterministic **Priority Waterfall Engine**:

1. **Offline Priority First**:
   - **Tier 1**: Sidecar `.ttml` (Apple-style word-by-word XML timestamps parsed by `TTMLParser.swift`).
   - **Tier 2**: Sidecar `.lrc` (Standard `[mm:ss.xx]` and Enhanced `<mm:ss.xx>` word-span LRC parsed by `LRCParser.swift`).
   - **Tier 3**: Embedded audio tag lyrics (`VORBIS_COMMENT` `LYRICS`/`UNSYNCEDLYRICS`, ID3v2 `USLT`/`SYLT`, M4A `©lyr`).
2. **Opt-In Online Priority Waterfall**:
   - Iterates through the user’s ordered provider list top-to-bottom (`Apple Music`, `Zarz-LRC`, `lrc.red`, `LRCLIB`, `BetterLyrics`, `LyricsPlus`, `Musixmatch`, `NetEase` for lyrics; `Deezer`, `Apple Music / iTunes`, `MusicBrainz + Cover Art Archive` for metadata and 1400×1400 artwork).
   - **Guarded Track Verification (`MornyeTrackMatcher`)**: Scores each candidate (`0–100%`) using normalized title similarity (`52%`), artist similarity (`33%`), and duration delta (`15%`, rejecting candidates with $>12\text{s}$ duration mismatch).

---

## 6. Apple Music iOS HIG UI Layer

- **Design Tokens (`DesignSystem.swift` & `AppleDesignSystem.tsx`)**:
  - Signature **Apple Music Red** (`#FA2D48`) accent with adaptive Dark (`#000000` / `#1C1C1E`), Light (`#F2F2F7` / `#FFFFFF`), and True OLED surfaces.
  - Native `.insetGrouped` table containers (`13px` continuous corners with hairline inset separators) and `51×31px` iOS capsule switches.
- **Two-Tier Artwork Cache & Palette Extraction (`ArtworkCache.swift` & `DominantColorExtractor.swift`)**:
  - Downsamples thumbnails to `300×300 px` in an `NSCache` memory tier + SHA-256 disk cache while loading full-resolution covers on demand for the Now Playing sheet.
  - Extracts dominant, secondary, and background gradient colors via K-Means clustering in `64×64` RGB space to drive the multi-layered Now Playing mesh backdrop.
