# Security Policy

## Supported Versions

Only the latest `1.0.x` release line of **Auric** (`com.paidguy.auric` / `@paidguy/auric`) receives security updates and patches.

| Version | Supported          |
| ------- | ------------------ |
| 1.0.x   | :white_check_mark: |
| < 1.0.0 | :x:                |

---

## Security Architecture & Privacy Guarantees

Auric is architected with an **offline-first, zero-telemetry** security model:

1. **No Embedded Secrets or API Keys**: Auric contains zero proprietary API keys, OAuth client secrets, analytics SDKs, or crash-reporting trackers.
2. **Sandboxed File System Access**: On iOS, external music folders selected via the `Files` app are accessed strictly through read-only iOS **Security-Scoped Bookmarks** (`URL.bookmarkData(options: .minimalBookmark)`), calling `startAccessingSecurityScopedResource()` and `stopAccessingSecurityScopedResource()` around directory scans and audio playback.
3. **Safe Binary Parsing (`FLACStreamInfoParser`)**: Our pure-Swift FLAC header parser validates the 4-byte `"fLaC"` magic signature and enforces strict bounds checking on metadata block lengths before reading `STREAMINFO`, `VORBIS_COMMENT`, and `PICTURE` blocks, preventing malformed audio files from causing out-of-bounds memory reads or excessive RAM allocation.
4. **Opt-In Network Isolation**: Online lyrics and metadata waterfall lookups (`LRCLIB`, `iTunes Search API`, `MusicBrainz`, `Cover Art Archive`) are strictly opt-in, transmit only sanitized song title/artist/album strings over HTTPS (`TLS 1.2+`), and enforce request timeouts and rate limiting.

---

## Reporting a Vulnerability

If you discover a security vulnerability in Auric (such as a buffer over-read in binary tag parsing, path traversal in playlist `.m3u8` resolution, or XSS in imported `.lrc`/`.ttml` lyrics rendering):

1. **Do Not Open a Public GitHub Issue**: Please do not disclose the vulnerability publicly until a fix has been released.
2. **Use GitHub Private Vulnerability Reporting**: Navigate to the **Security** tab of the `paidguy/Auric` repository and click **Report a vulnerability** to open a private security advisory directly with **paidguy**.
3. **Include Reproduction Details**:
   - Affected component (`ios/Auric/...` or `src/...`)
   - Minimal proof-of-concept input (e.g., crafted `.flac` header, `.lrc` file, or `.json` backup payload)
   - Impact assessment
4. **Response Timeline**: We aim to acknowledge vulnerability reports within **72 hours** and publish a verified fix within **14 days**.
