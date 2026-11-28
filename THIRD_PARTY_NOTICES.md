# Third-Party Open-Source Notices & Attributions

**Auric** (`com.paidguy.auric`) is licensed under the [PolyForm Noncommercial License 1.0.0](./LICENSE) (`Copyright © 2026 paidguy`).

Auric incorporates or links against the following third-party open-source libraries, system frameworks, and optional public web APIs. All third-party components are used in full compliance with their respective permissive licenses (MIT), which permit inclusion in source-available non-commercial distributions provided their copyright notices and permission texts are preserved below.

---

## 1. Native iOS Dependencies (`/ios`)

### GRDB.swift (`v6.29.3`)
- **Repository**: [https://github.com/groue/GRDB.swift](https://github.com/groue/GRDB.swift)
- **Author**: Gwendal Roué
- **License**: MIT License
- **Purpose in Auric**: SQLite database toolkit with Write-Ahead Logging (WAL) and Full-Text Search (FTS5) indexing for local audio tracks, albums, artists, playlists, tag overrides, and lyrics caches.

```text
Copyright (C) 2015-2024 Gwendal Roué

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

### Apple iOS SDK Frameworks
- **Frameworks Used**: `SwiftUI`, `AVFoundation`, `AudioToolbox`, `MediaPlayer`, `AVKit`, `UniformTypeIdentifiers`, `OSLog`, `UIKit`
- **Provider**: Apple Inc.
- **Purpose in Auric**: Hardware CoreAudio / `AVAudioEngine` bit-perfect and 6-band parametric EQ signal processing, Lock Screen / Control Center `MPNowPlayingInfoCenter` integration, AirPlay route selection (`AVRoutePickerView`), and security-scoped external folder access (`UIDocumentPickerViewController`).

---

## 2. CI / Verification Harness Dependencies (Not Bundled in App Binary)

### Zip (`marmelroy/Zip` `v2.1.2`)
- **Repository**: [https://github.com/marmelroy/Zip](https://github.com/marmelroy/Zip)
- **Author**: Roy Marmelstein
- **License**: MIT License
- **Purpose in Auric**: Compiled exclusively on macOS CI runners by `ios/scripts/verify_with_marmelroy_zip.sh` to verify that packaged unsigned `Auric.ipa` archives extract cleanly in third-party iOS sideloaders.

---

## 3. Optional Public Metadata & Synced Lyrics Services

Auric operates **100% offline by default** for all local audio playback, indexing, and sidecar lyrics. When online lyrics fallback or on-demand Song Info metadata lookup is used, Auric queries the following public services in accordance with their non-commercial/public API terms and User-Agent identification (`Auric/1.0.0 (https://github.com/paidguy/auric; com.paidguy.auric)`):

1. **LRCLIB** (`https://lrclib.net/api`) — Public crowd-sourced time-synced `.lrc` lyrics database (`LyricsProvider.swift`).
2. **MusicBrainz API & Cover Art Archive** (`https://musicbrainz.org/ws/2/`, `https://coverartarchive.org/`) — MetaBrainz Foundation public music encyclopedia (`MusicBrainzService.swift`).
3. **Apple iTunes Search API** (`https://itunes.apple.com/search`) — Public catalog metadata and album artwork lookup (`MusicBrainzService.swift`).
