# Security Policy

## Supported Versions

Only the latest `1.0.x` release line of **Auric** (`com.paidguy.auric`) receives security updates and patches.

| Version | Supported          |
| ------- | ------------------ |
| 1.0.x   | :white_check_mark: |
| < 1.0.0 | :x:                |

---

## Security Architecture & Privacy Guarantees

Auric is architected with an **offline-first, zero-telemetry** security model:

1. **No Embedded Secrets or API Keys**: Auric contains zero proprietary API keys, OAuth client secrets, analytics SDKs, or crash-reporting trackers.
2. **Sandboxed File System Access**: External music folders selected via the iOS `Files` app are accessed strictly through read-only iOS **Security-Scoped Bookmarks** (`FolderBookmarkManager.swift`), calling `startAccessingSecurityScopedResource()` and `stopAccessingSecurityScopedResource()` around directory scans and audio playback.
3. **Bounds-Checked Binary Parsing (`FLACParser` & `SafeBinaryReader`)**: Our pure-Swift FLAC header parser validates the 4-byte `"fLaC"` magic signature and enforces strict bounds checking on metadata block lengths before reading `STREAMINFO`, `VORBIS_COMMENT`, and `PICTURE` blocks, preventing malformed audio files from causing out-of-bounds memory reads or excessive RAM allocation.
4. **Client-Side Network Isolation**: Optional lyrics and metadata lookups (`LRCLIB`, `Apple iTunes Search API`, `MusicBrainz`, `Cover Art Archive`) transmit only sanitized song title/artist/album strings over HTTPS (`TLS 1.2+`) with strict request timeouts and rate limiting.

---

## Reporting a Vulnerability

If you discover a security vulnerability in Auric (such as a buffer over-read in binary tag parsing, path traversal in `.m3u8` playlist resolution, or malformed XML handling in `.ttml` lyrics parsing):

1. **Do Not Open a Public GitHub Issue**: Please do not disclose the vulnerability publicly until a fix has been released.
2. **Use GitHub Private Vulnerability Reporting**: Navigate to the **Security** tab of the `paidguy/auric` repository and click **Report a vulnerability** to open a private security advisory directly with **paidguy**.
3. **Include Reproduction Details**:
   - Affected component under `ios/Auric/...` or `ios/scripts/...`
   - Minimal proof-of-concept input (e.g., crafted `.flac` header, `.m3u8` playlist, or `.ttml` file)
   - Impact assessment
4. **Response Timeline**: We aim to acknowledge vulnerability reports within **72 hours** and publish a verified fix within **14 days**.
