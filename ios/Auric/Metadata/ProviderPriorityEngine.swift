import Foundation

// MARK: - Auric Lyrics Provider Priority Model

struct LyricsProviderConfigItem: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var subtitle: String
    var systemIcon: String
    var isExtension: Bool
    var supportsWordSync: Bool
    var isEnabled: Bool

    static let defaultProviders: [LyricsProviderConfigItem] = [
        LyricsProviderConfigItem(
            id: "apple_music",
            name: "Apple Music",
            subtitle: "Word-by-word synced lyrics (via proxy)",
            systemIcon: "music.note",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "zarz_lrc",
            name: "Zarz-LRC",
            subtitle: "Word-by-word Apple Music lyrics from Zarz-LRC",
            systemIcon: "checkmark.seal",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "lrcred",
            name: "lrc.red",
            subtitle: "Word-by-word Apple Music lyrics, matched by recording",
            systemIcon: "touchid",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "lrclib",
            name: "LRCLIB",
            subtitle: "Open-source synced lyrics database",
            systemIcon: "captions.bubble",
            isExtension: false,
            supportsWordSync: false,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "betterlyrics",
            name: "BetterLyrics",
            subtitle: "Word-by-word Apple Music lyrics for popular songs",
            systemIcon: "flame",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "lyricsplus",
            name: "LyricsPlus",
            subtitle: "Word-by-word karaoke lyrics (Apple/Musixmatch/Spotify/QQ, via proxy)",
            systemIcon: "quote.bubble",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "extension:apple-music",
            name: "Apple Music",
            subtitle: "Extension provider",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "genius",
            name: "Genius",
            subtitle: "Extension provider",
            systemIcon: "sparkles",
            isExtension: true,
            supportsWordSync: false,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "kugou",
            name: "Kugou",
            subtitle: "Extension provider",
            systemIcon: "music.quarternote.3",
            isExtension: true,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "youtube",
            name: "YouTube",
            subtitle: "Extension provider",
            systemIcon: "play.rectangle",
            isExtension: true,
            supportsWordSync: false,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "deezer",
            name: "Deezer",
            subtitle: "Extension provider",
            systemIcon: "opticaldisc",
            isExtension: true,
            supportsWordSync: false,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "spotify",
            name: "Spotify",
            subtitle: "Extension provider",
            systemIcon: "waveform",
            isExtension: true,
            supportsWordSync: false,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "qqmusic",
            name: "QQ Music",
            subtitle: "QQ Music (good for Chinese songs, direct API)",
            systemIcon: "music.note.list",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "musixmatch",
            name: "Musixmatch",
            subtitle: "Largest lyrics database (multi-language)",
            systemIcon: "character.bubble",
            isExtension: false,
            supportsWordSync: true,
            isEnabled: true
        ),
        LyricsProviderConfigItem(
            id: "netease",
            name: "Netease",
            subtitle: "NetEase Cloud Music (good for Asian songs)",
            systemIcon: "cloud",
            isExtension: false,
            supportsWordSync: false,
            isEnabled: true
        )
    ]
}

// MARK: - Mornye-Inspired Metadata Provider Priority Model

struct MetadataProviderConfigItem: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var subtitle: String
    var detailSummary: String
    var systemIcon: String
    var isExtension: Bool
    var version: String
    var rateLimitNote: String
    var isEnabled: Bool

    static let defaultProviders: [MetadataProviderConfigItem] = [
        MetadataProviderConfigItem(
            id: "deezer",
            name: "Deezer",
            subtitle: "Extension",
            detailSummary: "Complete release, disc, barcode, credits, explicit & hi-res artwork metadata",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.3.9",
            rateLimitNote: "No rate limits (Recommended Primary)",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "amazon",
            name: "Amazon Music",
            subtitle: "Extension",
            detailSummary: "Per-track Dolby Atmos tags, complete release metadata & original artwork",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "2.3.16",
            rateLimitNote: "Resilient session",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "apple-music",
            name: "Apple Music",
            subtitle: "Extension",
            detailSummary: "Guarded track matching, bounded caching, editorial & 1400×1400 artwork",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.4.15",
            rateLimitNote: "High availability",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "bugs-music",
            name: "Bugs Music",
            subtitle: "Extension",
            detailSummary: "Korean track & album details, artist catalogs, TOP100 and genre charts",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "2.0.5",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "genie-music",
            name: "Genie Music",
            subtitle: "Extension",
            detailSummary: "Track details, albums, paginated artist catalogs and TOP200 charts",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "2.0.4",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "jiosaavn",
            name: "JioSaavn",
            subtitle: "Extension",
            detailSummary: "South Asian catalog with album, playlist, artist & release metadata",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.0.10",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "melon-music",
            name: "Melon Music",
            subtitle: "Extension",
            detailSummary: "Korean song search, album/artist catalogs, DJ playlists & HOT100",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "2.0.4",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "qobuz-web",
            name: "Qobuz",
            subtitle: "Extension",
            detailSummary: "Hi-Res studio metadata, performer credits, multi-disc totals & original covers",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.2.25",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "soundcloud",
            name: "SoundCloud",
            subtitle: "Extension",
            detailSummary: "Independent releases, remixes, DJ sets & artist profile metadata",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.0.14",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "spotify-web",
            name: "Spotify Web",
            subtitle: "Extension",
            detailSummary: "Complete native release, disc, catalog ID, credits & guarded genre enrichment",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.10.6",
            rateLimitNote: "May rate limit after burst requests",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "tidal-web",
            name: "Tidal",
            subtitle: "Extension",
            detailSummary: "Master release metadata, composer/lyricist credits, ISRC & explicit tags",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "1.2.11",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "ytmusic-spotiflac",
            name: "YouTube Music",
            subtitle: "Extension",
            detailSummary: "Native album, artist, explicit, release & song-credit catalog enrichment",
            systemIcon: "puzzlepiece.extension.fill",
            isExtension: true,
            version: "2.4.6",
            rateLimitNote: "Standard",
            isEnabled: true
        ),
        MetadataProviderConfigItem(
            id: "musicbrainz",
            name: "MusicBrainz + Cover Art Archive",
            subtitle: "Built-in",
            detailSummary: "Open music encyclopedia with recording MBIDs, release dates & archival covers",
            systemIcon: "building.columns.fill",
            isExtension: false,
            version: "2.0.0",
            rateLimitNote: "1 req/sec polite limit",
            isEnabled: true
        )
    ]
}

// MARK: - Mornye Extension Registry Manifest Model

struct MornyeExtensionManifest: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var displayName: String
    var version: String
    var category: String
    var description: String
    var tags: [String]
    var sha256Prefix: String
    var minAppVersion: String
    var isInstalled: Bool
    var healthStatus: String

    static let defaultRegistry: [MornyeExtensionManifest] = [
        MornyeExtensionManifest(
            id: "deezer",
            displayName: "Deezer",
            version: "1.3.9",
            category: "download",
            description: "Deezer metadata and lossless provider with complete release, disc, barcode, credits, explicit, genre, rights, and high-resolution artwork metadata.",
            tags: ["deezer", "lossless", "metadata", "search"],
            sha256Prefix: "ac681cef3f91cc4d",
            minAppVersion: "4.2.0",
            isInstalled: true,
            healthStatus: "Healthy (28ms)"
        ),
        MornyeExtensionManifest(
            id: "apple-music",
            displayName: "Apple Music",
            version: "1.4.15",
            category: "integration",
            description: "Apple Music metadata and lyrics provider with guarded track matching, bounded caching, resilient requests, and complete release metadata.",
            tags: ["apple", "metadata", "lyrics", "search"],
            sha256Prefix: "5b1de1be20943648",
            minAppVersion: "4.2.3",
            isInstalled: true,
            healthStatus: "Healthy (41ms)"
        ),
        MornyeExtensionManifest(
            id: "spotify-web",
            displayName: "Spotify Web",
            version: "1.10.6",
            category: "integration",
            description: "Spotify metadata provider with complete native release, disc, catalog ID, credits, and artwork metadata plus guarded genre enrichment.",
            tags: ["spotify", "web", "streaming", "homefeed"],
            sha256Prefix: "8ed483f6c451a3af",
            minAppVersion: "4.3.0",
            isInstalled: true,
            healthStatus: "Healthy · Rate Guard Active"
        ),
        MornyeExtensionManifest(
            id: "amazon",
            displayName: "Amazon Music",
            version: "2.3.16",
            category: "download",
            description: "Amazon Music metadata with per-track Dolby Atmos tags when provided by Amazon, complete release metadata, original artwork, and lossless tags.",
            tags: ["amazon", "lossless", "metadata", "search"],
            sha256Prefix: "6a8c3a141a0ddf8e",
            minAppVersion: "4.9.1",
            isInstalled: true,
            healthStatus: "Healthy (62ms)"
        ),
        MornyeExtensionManifest(
            id: "qobuz-web",
            displayName: "Qobuz",
            version: "1.2.25",
            category: "download",
            description: "Qobuz metadata provider with resilient album search and track recovery, complete release metadata, credits, multi-disc totals, and original artwork.",
            tags: ["qobuz", "lossless", "metadata", "search"],
            sha256Prefix: "9c41e82a7014bc19",
            minAppVersion: "4.4.0",
            isInstalled: true,
            healthStatus: "Healthy (54ms)"
        ),
        MornyeExtensionManifest(
            id: "tidal-web",
            displayName: "Tidal",
            version: "1.2.11",
            category: "download",
            description: "TIDAL metadata and search provider with complete release, credits, explicit, and disc metadata from TIDAL Web.",
            tags: ["tidal", "lossless", "metadata", "search"],
            sha256Prefix: "4f92d10bc88e1120",
            minAppVersion: "4.4.0",
            isInstalled: true,
            healthStatus: "Healthy (49ms)"
        ),
        MornyeExtensionManifest(
            id: "ytmusic-spotiflac",
            displayName: "YouTube Music",
            version: "2.4.6",
            category: "download",
            description: "YouTube Music metadata provider with native album, artist, explicit, release, and song-credit metadata plus validated catalog enrichment.",
            tags: ["youtube", "ytmusic", "metadata", "search", "homefeed"],
            sha256Prefix: "f9e61bf9129ecf4f",
            minAppVersion: "4.5.1",
            isInstalled: true,
            healthStatus: "Healthy (75ms)"
        ),
        MornyeExtensionManifest(
            id: "soundcloud",
            displayName: "SoundCloud",
            version: "1.0.14",
            category: "download",
            description: "SoundCloud metadata provider. Search tracks, albums, playlists, and independent artists.",
            tags: ["soundcloud", "metadata", "search"],
            sha256Prefix: "1f0d062fcd604c22",
            minAppVersion: "4.9.1",
            isInstalled: true,
            healthStatus: "Healthy (68ms)"
        ),
        MornyeExtensionManifest(
            id: "bugs-music",
            displayName: "Bugs Music",
            version: "2.0.5",
            category: "integration",
            description: "Bugs Music metadata provider with accurate track and album details, artist catalogs, TOP100, and genre charts.",
            tags: ["bugs", "korean", "metadata", "search", "homefeed"],
            sha256Prefix: "7a12bc9081ef3412",
            minAppVersion: "4.3.0",
            isInstalled: true,
            healthStatus: "Healthy (82ms)"
        ),
        MornyeExtensionManifest(
            id: "melon-music",
            displayName: "Melon Music",
            version: "2.0.4",
            category: "integration",
            description: "Melon Music metadata provider with song search, album and artist catalogs, DJ playlists, and TOP100/HOT100 charts.",
            tags: ["melon", "korean", "metadata", "search", "playlist"],
            sha256Prefix: "3d88e104fa9211bc",
            minAppVersion: "4.3.0",
            isInstalled: true,
            healthStatus: "Healthy (88ms)"
        ),
        MornyeExtensionManifest(
            id: "genie-music",
            displayName: "Genie Music",
            version: "2.0.4",
            category: "integration",
            description: "Genie Music metadata provider with track details, albums, paginated artist catalogs, and TOP200 charts.",
            tags: ["genie", "korean", "metadata", "search"],
            sha256Prefix: "8b19c44e0192fa11",
            minAppVersion: "4.3.0",
            isInstalled: true,
            healthStatus: "Healthy (90ms)"
        ),
        MornyeExtensionManifest(
            id: "jiosaavn",
            displayName: "JioSaavn",
            version: "1.0.10",
            category: "download",
            description: "Search JioSaavn tracks with album, playlist, artist metadata and regional catalog enrichment.",
            tags: ["jiosaavn", "metadata", "search", "homefeed"],
            sha256Prefix: "2c71f99a3104dd81",
            minAppVersion: "4.2.0",
            isInstalled: true,
            healthStatus: "Healthy (77ms)"
        )
    ]
}

// MARK: - Provider Waterfall Step Trace

enum ProviderStepStatus: String, Codable, Sendable {
    case matched = "Matched"
    case noMatch = "No Match"
    case skipped = "Skipped"
    case rateLimited = "Rate Limited"
    case timeout = "Timeout"
}

struct ProviderWaterfallStep: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var rank: Int
    var providerId: String
    var providerName: String
    var isExtension: Bool
    var status: ProviderStepStatus
    var latencyMs: Int
    var matchConfidence: Int
    var detailNote: String
}

// MARK: - Mornye Guarded Track Identity & Artist Matching Engine

enum MornyeTrackMatcher {
    private static let versionKeywords: [String] = [
        "remix", "mix", "live", "acoustic", "instrumental", "karaoke",
        "sped up", "slowed", "reverb", "edit", "vip", "dub", "demo", "unplugged"
    ]

    /// Strips non-identity annotations like `(feat. X)`, `(with Y)`, `[From "Z"]` while preserving distinct recording versions (`Remix`, `Live`, `Tiger Style Mix`).
    static func normalizeTrackIdentityTitle(_ rawTitle: String, separateVersion: String? = nil) -> (baseTitle: String, versionToken: String) {
        var working = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        // Convert trailing "- Remix" or "- Live ..." into parenthetical form for uniform version extraction
        if let dashRange = working.range(of: " - ", options: .backwards) {
            let suffix = String(working[dashRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerSuffix = suffix.lowercased()
            if versionKeywords.contains(where: { lowerSuffix.contains($0) }) {
                working = String(working[..<dashRange.lowerBound]) + " (\(suffix))"
            }
        }

        if let separateVersion, !separateVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working += " (\(separateVersion))"
        }

        var extractedVersions: [String] = []
        let bracketPattern = #"\(([^)]+)\)|\[([^\]]+)\]"#
        if let regex = try? NSRegularExpression(pattern: bracketPattern, options: [.caseInsensitive]) {
            let nsString = working as NSString
            let matches = regex.matches(in: working, options: [], range: NSRange(location: 0, length: nsString.length))

            for match in matches.reversed() {
                let fullText = nsString.substring(with: match.range)
                let inner = String(fullText.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                let lowerInner = inner.lowercased()

                let isNonIdentityAnnotation =
                    lowerInner.hasPrefix("feat.") ||
                    lowerInner.hasPrefix("feat ") ||
                    lowerInner.hasPrefix("ft.") ||
                    lowerInner.hasPrefix("ft ") ||
                    lowerInner.hasPrefix("from ") ||
                    lowerInner.hasPrefix("explicit") ||
                    (lowerInner.hasPrefix("with ") && !versionKeywords.contains(where: { lowerInner.contains($0) })) ||
                    (lowerInner.contains("remaster") && !versionKeywords.contains(where: { lowerInner.contains($0) }))

                if isNonIdentityAnnotation {
                    working = (working as NSString).replacingCharacters(in: match.range, with: "")
                } else if versionKeywords.contains(where: { lowerInner.contains($0) }) {
                    extractedVersions.insert(collapseAlphanumeric(lowerInner), at: 0)
                    working = (working as NSString).replacingCharacters(in: match.range, with: "")
                }
            }
        }

        let cleanBase = collapseAlphanumeric(working.lowercased())
        let versionToken = extractedVersions.joined(separator: " ")
        return (cleanBase, versionToken)
    }

    static func trackTitlesMatch(
        expectedTitle: String,
        candidateTitle: String,
        candidateVersion: String? = nil
    ) -> Bool {
        let lhs = normalizeTrackIdentityTitle(expectedTitle)
        let rhs = normalizeTrackIdentityTitle(candidateTitle, separateVersion: candidateVersion)
        guard !lhs.baseTitle.isEmpty && !rhs.baseTitle.isEmpty else { return false }
        guard lhs.baseTitle == rhs.baseTitle else { return false }
        return lhs.versionToken == rhs.versionToken
    }

    /// Splits artist strings preserving separators (`,`, `&`, `;`, `/`, `feat.`, `with`) before normalizing punctuation.
    static func splitArtists(_ rawArtists: String) -> [String] {
        var unified = rawArtists
        let separators = [" feat. ", " ft. ", " featuring ", " with ", " & ", ";", ",", "/"]
        for sep in separators {
            unified = unified.replacingOccurrences(of: sep, with: "|", options: .caseInsensitive)
        }
        return unified
            .split(separator: "|")
            .map { collapseAlphanumeric($0.lowercased()) }
            .filter { !$0.isEmpty }
    }

    static func artistNamesMatch(_ expectedArtists: String, _ candidateArtists: String) -> Bool {
        let lhs = Set(splitArtists(expectedArtists))
        let rhs = Set(splitArtists(candidateArtists))
        if lhs.isEmpty || rhs.isEmpty { return true }
        if !lhs.intersection(rhs).isEmpty { return true }
        for a in lhs {
            for b in rhs where (a.count >= 4 && b.contains(a)) || (b.count >= 4 && a.contains(b)) {
                return true
            }
        }
        return false
    }

    /// Computes a 0..100 confidence score using Mornye's ISRC, title+version, artist intersection, and duration tolerance rules.
    static func scoreCandidate(
        expectedTitle: String,
        expectedArtist: String,
        expectedDurationSeconds: Double,
        expectedISRC: String? = nil,
        candidateTitle: String,
        candidateArtist: String,
        candidateDurationSeconds: Double?,
        candidateISRC: String? = nil,
        candidateVersion: String? = nil
    ) -> Int {
        // Reject 30s preview clips when the source track is a full song (>60s)
        if let candDur = candidateDurationSeconds, expectedDurationSeconds > 60, candDur > 0 && candDur <= 35 {
            return 0
        }

        let titleExact = trackTitlesMatch(
            expectedTitle: expectedTitle,
            candidateTitle: candidateTitle,
            candidateVersion: candidateVersion
        )
        let artistMatch = artistNamesMatch(expectedArtist, candidateArtist)

        if let expISRC = expectedISRC?.trimmingCharacters(in: .whitespacesAndNewlines),
           !expISRC.isEmpty,
           let candISRC = candidateISRC?.trimmingCharacters(in: .whitespacesAndNewlines),
           !candISRC.isEmpty {
            if expISRC.caseInsensitiveCompare(candISRC) != .orderedSame {
                return 0
            }
            // ISRC matches: still require same recording version (e.g. don't match Live to Studio)
            guard titleExact && artistMatch else { return 0 }
            if let candDur = candidateDurationSeconds, candDur > 0, expectedDurationSeconds > 0 {
                let delta = abs(candDur - expectedDurationSeconds)
                return delta <= 3.0 ? 100 : 95
            }
            return 96
        }

        guard titleExact && artistMatch else {
            let lhsBase = normalizeTrackIdentityTitle(expectedTitle).baseTitle
            let rhsBase = normalizeTrackIdentityTitle(candidateTitle, separateVersion: candidateVersion).baseTitle
            if !lhsBase.isEmpty && lhsBase == rhsBase && artistMatch {
                return 55
            }
            return 0
        }

        var score = 84
        if let candDur = candidateDurationSeconds, candDur > 0, expectedDurationSeconds > 0 {
            let delta = abs(candDur - expectedDurationSeconds)
            if delta <= 2.0 {
                score += 14
            } else if delta <= 5.0 {
                score += 9
            } else if delta <= 10.0 {
                score += 3
            } else {
                // Reject duration mismatch > 12s when no ISRC is present
                return 0
            }
        }
        return min(99, score)
    }

    private static func collapseAlphanumeric(_ text: String) -> String {
        let scalars = text.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
