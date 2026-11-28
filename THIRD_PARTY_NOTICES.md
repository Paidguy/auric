# Third-Party Open-Source Notices & Attributions

**Auric** (`com.paidguy.auric` / `@paidguy/auric`) is licensed under the [PolyForm Noncommercial License 1.0.0](./LICENSE) (`Copyright © 2026 paidguy`).

Auric incorporates or links against the following third-party open-source libraries, system frameworks, and optional public web APIs. All third-party components are used in full compliance with their respective permissive licenses (MIT, ISC, Apache-2.0), which permit inclusion in source-available non-commercial distributions provided their copyright notices and permission texts are preserved below.

---

## 1. Native iOS Dependencies (`/ios`)

### GRDB.swift (`v6.29.3`)
- **Repository**: [https://github.com/groue/GRDB.swift](https://github.com/groue/GRDB.swift)
- **Author**: Gwendal Roué
- **License**: MIT License
- **Purpose in Auric**: SQLite database toolkit with Write-Ahead Logging (WAL) and Full-Text Search (FTS5) indexing for local audio tracks, albums, artists, playlists, and lyrics caches.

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
- **Frameworks Used**: `SwiftUI`, `AVFoundation`, `AudioToolbox`, `Accelerate`, `MediaPlayer`, `AVKit`, `UniformTypeIdentifiers`, `OSLog`
- **Provider**: Apple Inc.
- **Purpose in Auric**: Hardware CoreAudio / `AVAudioEngine` bit-perfect and 6-band parametric EQ signal processing, Lock Screen / Control Center `MPNowPlayingInfoCenter` integration, AirPlay route selection (`AVRoutePickerView`), and security-scoped external folder access (`UIDocumentPickerViewController`).

---

## 2. Interactive Studio Companion Dependencies (`/src`)

### React & React DOM (`v19.0.1`)
- **Repository**: [https://github.com/facebook/react](https://github.com/facebook/react)
- **Copyright**: Copyright (c) Meta Platforms, Inc. and affiliates.
- **License**: MIT License

```text
MIT License

Copyright (c) Meta Platforms, Inc. and affiliates.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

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

### Lucide Icons (`lucide-react` `v0.546.0`)
- **Repository**: [https://github.com/lucide-icons/lucide](https://github.com/lucide-icons/lucide)
- **Copyright**: Copyright (c) 2020–2026 Lucide Contributors; Portions Copyright (c) 2013–2023 Cole Bemis (Feather Icons)
- **License**: ISC License / MIT License

```text
ISC License

Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2023 as part of
Feather (MIT). All other copyright (c) for Lucide are held by Lucide Contributors
2020-2026.

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH
REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY
AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT,
INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR
OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
PERFORMANCE OF THIS SOFTWARE.
```

---

### Tailwind CSS & `@tailwindcss/vite` (`v4.3.3`)
- **Repository**: [https://github.com/tailwindlabs/tailwindcss](https://github.com/tailwindlabs/tailwindcss)
- **Copyright**: Copyright (c) Tailwind Labs, Inc.
- **License**: MIT License

---

### Vite & `@vitejs/plugin-react` (`v8.3.0` / `v6.1.1`)
- **Repository**: [https://github.com/vitejs/vite](https://github.com/vitejs/vite)
- **Copyright**: Copyright (c) 2019–present, VoidZero Inc. and Vite contributors
- **License**: MIT License

---

### TypeScript (`v7.0.2`)
- **Repository**: [https://github.com/microsoft/TypeScript](https://github.com/microsoft/TypeScript)
- **Copyright**: Copyright (c) Microsoft Corporation
- **License**: Apache License 2.0

---

## 3. Opt-In Public Metadata & Synced Lyrics Services

Auric operates **100% offline by default**. When the user explicitly triggers or enables online lyrics or metadata lookups, Auric queries the following public services in accordance with their non-commercial/public API terms and User-Agent identification (`Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)`):

1. **LRCLIB** (`https://lrclib.net/api`) — Public crowd-sourced time-synced `.lrc` lyrics database.
2. **MusicBrainz API & Cover Art Archive** (`https://musicbrainz.org/ws/2/`, `https://coverartarchive.org/`) — MetaBrainz Foundation public music encyclopedia (rate-limited to $\le 1$ request/second with compliant `User-Agent`).
3. **Apple iTunes Search API** (`https://itunes.apple.com/search`) — Public catalog metadata and album artwork lookup.
