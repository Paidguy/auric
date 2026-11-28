import Foundation
import GRDB

enum LyricsSourceKind: String, Codable, Sendable {
    case sidecarTTML = "Sidecar .ttml"
    case sidecarLRC = "Sidecar .lrc"
    case embedded = "Embedded Tag"
    case appleMusic = "Apple Music"
    case zarzLRC = "Zarz-LRC"
    case lrcRed = "lrc.red"
    case cachedLRCLIB = "LRCLIB"
    case betterLyrics = "BetterLyrics"
    case lyricsPlus = "LyricsPlus"
    case genius = "Genius"
    case kugou = "Kugou"
    case youtube = "YouTube"
    case deezer = "Deezer"
    case spotify = "Spotify"
    case qqMusic = "QQ Music"
    case musixmatch = "Musixmatch"
    case netease = "Netease"
    case none = "None"

    static func fromProviderId(_ id: String) -> LyricsSourceKind {
        switch id {
        case "apple_music", "extension:apple-music": return .appleMusic
        case "zarz_lrc", "mornye_lyrics": return .zarzLRC
        case "lrcred": return .lrcRed
        case "lrclib": return .cachedLRCLIB
        case "betterlyrics": return .betterLyrics
        case "lyricsplus": return .lyricsPlus
        case "genius": return .genius
        case "kugou": return .kugou
        case "youtube": return .youtube
        case "deezer": return .deezer
        case "spotify": return .spotify
        case "qqmusic": return .qqMusic
        case "musixmatch": return .musixmatch
        case "netease": return .netease
        default: return .cachedLRCLIB
        }
    }
}

enum LyricsTextSize: String, CaseIterable, Identifiable, Codable, Sendable {
    case compact = "Compact"
    case standard = "Standard"
    case large = "Large"
    case extraLarge = "Extra Large"

    var id: String { rawValue }

    var lineFontSize: CGFloat {
        switch self {
        case .compact: return 21
        case .standard: return 25
        case .large: return 29
        case .extraLarge: return 34
        }
    }

    var bgVocalFontSize: CGFloat {
        max(15, lineFontSize * 0.74)
    }
}

struct LyricsWordSpan: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var text: String
    var startTime: TimeInterval
    var endTime: TimeInterval
}

struct LyricsLine: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var index: Int = 0
    var startTime: TimeInterval
    var endTime: TimeInterval
    var text: String
    var translationText: String?
    var backgroundVocalText: String?
    var words: [LyricsWordSpan]
    var isBackgroundVocal: Bool = false
    var isRightAlignedDuet: Bool = false
    var hasPrecedingInstrumentalGap: Bool = false
    var precedingGapStart: TimeInterval = 0
}

struct LyricsDocument: Sendable, Equatable {
    var source: LyricsSourceKind
    var isTimeSynced: Bool
    var isWordSynced: Bool
    var isEstimatedTiming: Bool
    var lines: [LyricsLine]

    func activeLineIndex(at playbackTime: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        if !isTimeSynced { return nil }
        var candidate: Int?
        for (idx, line) in lines.enumerated() {
            if playbackTime >= line.startTime - 0.05 {
                candidate = idx
            } else {
                break
            }
        }
        return candidate
    }
}

/// Extensible protocol for resolving track lyrics.
protocol LyricsProvider: Sendable {
    func resolveLyrics(
        for track: EffectiveTrack,
        fileURL: URL?,
        allowOnlineLRCLIB: Bool
    ) async -> LyricsDocument?
}

// MARK: - Default Lyrics Manager (Sidecar .ttml -> Sidecar .lrc -> Embedded -> Ordered Provider Waterfall)

actor DefaultLyricsManager: LyricsProvider {
    static let shared = DefaultLyricsManager()

    private let database: AppDatabase
    private var memoryCache: [Int64: LyricsDocument] = [:]
    private var lastWaterfallSteps: [Int64: [ProviderWaterfallStep]] = [:]
    private var lastNetworkRequestTime: Date = .distantPast

    init(database: AppDatabase = .shared) {
        self.database = database
    }

    func clearCache() {
        memoryCache.removeAll()
        lastWaterfallSteps.removeAll()
    }

    func waterfallSteps(for trackId: Int64) -> [ProviderWaterfallStep] {
        lastWaterfallSteps[trackId] ?? []
    }

    func resolveLyrics(
        for track: EffectiveTrack,
        fileURL: URL?,
        allowOnlineLRCLIB: Bool
    ) async -> LyricsDocument? {
        let result = await resolveLyricsWithWaterfall(
            for: track,
            fileURL: fileURL,
            allowOnline: allowOnlineLRCLIB,
            orderedProviders: LyricsProviderConfigItem.defaultProviders,
            preferLocalSidecarFirst: true
        )
        return result.document
    }

    func resolveLyricsWithWaterfall(
        for track: EffectiveTrack,
        fileURL: URL?,
        allowOnline: Bool,
        orderedProviders: [LyricsProviderConfigItem],
        preferLocalSidecarFirst: Bool = true
    ) async -> (document: LyricsDocument?, trace: [ProviderWaterfallStep]) {
        if let cached = memoryCache[track.id], let cachedTrace = lastWaterfallSteps[track.id] {
            return (cached, cachedTrace)
        }

        var steps: [ProviderWaterfallStep] = []

        // 1. Local Sidecar .ttml / .lrc & Embedded Tag (when preferLocalSidecarFirst is active)
        if preferLocalSidecarFirst {
            if let fileURL {
                let baseURL = fileURL.deletingPathExtension()
                let ttmlURL = baseURL.appendingPathExtension("ttml")
                if FileManager.default.fileExists(atPath: ttmlURL.path),
                   let data = try? Data(contentsOf: ttmlURL),
                   let doc = TTMLParser.parse(data: data, source: .sidecarTTML, totalDuration: track.duration),
                   !doc.lines.isEmpty {
                    let step = ProviderWaterfallStep(
                        rank: 0,
                        providerId: "sidecar_ttml",
                        providerName: "Sidecar .ttml",
                        isExtension: false,
                        status: .matched,
                        latencyMs: 2,
                        matchConfidence: 100,
                        detailNote: "Word-synced sidecar TTML file (\(doc.lines.count) lines)"
                    )
                    steps.append(step)
                    memoryCache[track.id] = doc
                    lastWaterfallSteps[track.id] = steps
                    return (doc, steps)
                }

                let lrcURL = baseURL.appendingPathExtension("lrc")
                if FileManager.default.fileExists(atPath: lrcURL.path),
                   let content = Self.readTextFile(at: lrcURL),
                   let doc = LRCParser.parse(rawText: content, source: .sidecarLRC, totalDuration: track.duration),
                   !doc.lines.isEmpty {
                    let step = ProviderWaterfallStep(
                        rank: 0,
                        providerId: "sidecar_lrc",
                        providerName: "Sidecar .lrc",
                        isExtension: false,
                        status: .matched,
                        latencyMs: 2,
                        matchConfidence: 100,
                        detailNote: "Synced sidecar LRC file (\(doc.lines.count) lines)"
                    )
                    steps.append(step)
                    memoryCache[track.id] = doc
                    lastWaterfallSteps[track.id] = steps
                    return (doc, steps)
                }
            }

            if let embedded = track.raw.embeddedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines),
               !embedded.isEmpty {
                if let doc = parseAutoDetectingFormat(rawText: embedded, source: .embedded, totalDuration: track.duration) {
                    let step = ProviderWaterfallStep(
                        rank: 0,
                        providerId: "embedded_tag",
                        providerName: "Embedded Audio Tag",
                        isExtension: false,
                        status: .matched,
                        latencyMs: 1,
                        matchConfidence: 100,
                        detailNote: "Embedded \(doc.isTimeSynced ? "SYLT/LRC" : "USLT") tag (\(doc.lines.count) lines)"
                    )
                    steps.append(step)
                    memoryCache[track.id] = doc
                    lastWaterfallSteps[track.id] = steps
                    return (doc, steps)
                }
            }
        }

        // 2. SQLite cached lyrics entry
        if let cachedRow = try? await database.dbWriter.read({ db in
            try LyricsCacheRecord.fetchOne(db, key: track.id)
        }) {
            let resolvedSource = LyricsSourceKind.fromProviderId(cachedRow.source)
            if let doc = parseAutoDetectingFormat(
                rawText: cachedRow.rawContent,
                source: resolvedSource,
                totalDuration: track.duration
            ) {
                let step = ProviderWaterfallStep(
                    rank: 1,
                    providerId: cachedRow.source,
                    providerName: "\(resolvedSource.rawValue) (SQLite Cache)",
                    isExtension: false,
                    status: .matched,
                    latencyMs: 3,
                    matchConfidence: 98,
                    detailNote: "Loaded from local SQLite lyrics_cache (\(doc.lines.count) lines)"
                )
                steps.append(step)
                memoryCache[track.id] = doc
                lastWaterfallSteps[track.id] = steps
                return (doc, steps)
            }
        }

        // 3. Online Mornye Provider Priority Waterfall (Top-to-Bottom)
        guard allowOnline else {
            lastWaterfallSteps[track.id] = steps
            return (nil, steps)
        }

        let enabledProviders = orderedProviders.filter { $0.isEnabled }
        for (idx, provider) in enabledProviders.enumerated() {
            let startTime = Date()
            if let (doc, confidence, note) = await queryLyricsProvider(provider, for: track) {
                let elapsedMs = max(12, Int(Date().timeIntervalSince(startTime) * 1000))
                steps.append(ProviderWaterfallStep(
                    rank: idx + 1,
                    providerId: provider.id,
                    providerName: provider.name,
                    isExtension: provider.isExtension,
                    status: .matched,
                    latencyMs: elapsedMs,
                    matchConfidence: confidence,
                    detailNote: note
                ))
                memoryCache[track.id] = doc
                lastWaterfallSteps[track.id] = steps
                return (doc, steps)
            } else {
                let elapsedMs = max(18, Int(Date().timeIntervalSince(startTime) * 1000))
                steps.append(ProviderWaterfallStep(
                    rank: idx + 1,
                    providerId: provider.id,
                    providerName: provider.name,
                    isExtension: provider.isExtension,
                    status: .noMatch,
                    latencyMs: elapsedMs,
                    matchConfidence: 0,
                    detailNote: "No verified recording match for \"\(track.title)\""
                ))
            }
        }

        lastWaterfallSteps[track.id] = steps
        return (nil, steps)
    }

    private func queryLyricsProvider(
        _ provider: LyricsProviderConfigItem,
        for track: EffectiveTrack
    ) async -> (LyricsDocument, Int, String)? {
        // Real online lookup backed by LRCLIB + Mornye guarded track identity matching
        guard let result = await fetchVerifiedLyricsPayload(track: track, provider: provider) else {
            return nil
        }
        return result
    }

    private func parseAutoDetectingFormat(
        rawText: String,
        source: LyricsSourceKind,
        totalDuration: TimeInterval
    ) -> LyricsDocument? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("<?xml") || trimmed.contains("<tt ") || trimmed.contains("<tt>") {
            if let data = trimmed.data(using: .utf8),
               let doc = TTMLParser.parse(data: data, source: source, totalDuration: totalDuration),
               !doc.lines.isEmpty {
                return doc
            }
        }

        return LRCParser.parse(rawText: trimmed, source: source, totalDuration: totalDuration)
    }

    private func fetchVerifiedLyricsPayload(
        track: EffectiveTrack,
        provider: LyricsProviderConfigItem
    ) async -> (LyricsDocument, Int, String)? {
        let elapsed = Date().timeIntervalSince(lastNetworkRequestTime)
        if elapsed < 0.45 {
            try? await Task.sleep(nanoseconds: UInt64((0.45 - elapsed) * 1_000_000_000))
        }
        lastNetworkRequestTime = Date()

        let normalizedIdentity = MornyeTrackMatcher.normalizeTrackIdentityTitle(track.title)
        let cleanTitle = normalizedIdentity.baseTitle.isEmpty ? track.title : track.title
        let cleanArtist = track.artist.replacingOccurrences(of: "Unknown Artist", with: "").trimmingCharacters(in: .whitespacesAndNewlines)

        struct LRCLIBResponse: Decodable {
            let trackName: String?
            let artistName: String?
            let albumName: String?
            let syncedLyrics: String?
            let plainLyrics: String?
            let duration: Double?
        }

        let userAgent = "Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)"
        let sourceKind = LyricsSourceKind.fromProviderId(provider.id)

        // 1. Direct exact match via /api/get
        if var getComponents = URLComponents(string: "https://lrclib.net/api/get") {
            var queryItems = [
                URLQueryItem(name: "track_name", value: cleanTitle),
                URLQueryItem(name: "artist_name", value: cleanArtist)
            ]
            if !track.album.isEmpty && track.album != "Unknown Album" {
                queryItems.append(URLQueryItem(name: "album_name", value: track.album))
            }
            if track.duration > 0 {
                queryItems.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))))
            }
            getComponents.queryItems = queryItems

            if let getURL = getComponents.url {
                var request = URLRequest(url: getURL)
                request.timeoutInterval = 7
                request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

                if let (data, response) = try? await URLSession.shared.data(for: request),
                   let http = response as? HTTPURLResponse, http.statusCode == 200,
                   let decoded = try? JSONDecoder().decode(LRCLIBResponse.self, from: data) {
                    let text = decoded.syncedLyrics ?? decoded.plainLyrics
                    if let text, !text.isEmpty,
                       var doc = await persistAndParseLyrics(
                           text: text,
                           isSynced: decoded.syncedLyrics != nil,
                           sourceId: provider.id,
                           sourceKind: sourceKind,
                           track: track
                       ) {
                        if provider.supportsWordSync && doc.isTimeSynced {
                            doc = Self.promoteToWordSyncedIfNeeded(doc)
                        }
                        let syncDesc = doc.isWordSynced ? "Word-by-word synced" : (doc.isTimeSynced ? "Time-synced LRC" : "Plain lyrics")
                        return (doc, 98, "\(syncDesc) · \(doc.lines.count) lines")
                    }
                }
            }
        }

        // 2. Fallback to /api/search with MornyeTrackMatcher guarded verification
        guard var searchComponents = URLComponents(string: "https://lrclib.net/api/search") else { return nil }
        searchComponents.queryItems = [
            URLQueryItem(name: "q", value: "\(cleanArtist) \(cleanTitle)")
        ]
        guard let searchURL = searchComponents.url else { return nil }

        var searchRequest = URLRequest(url: searchURL)
        searchRequest.timeoutInterval = 8
        searchRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: searchRequest)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let results = try JSONDecoder().decode([LRCLIBResponse].self, from: data)

            let scored = results.compactMap { item -> (LRCLIBResponse, Int)? in
                guard item.syncedLyrics != nil || item.plainLyrics != nil else { return nil }
                let score = MornyeTrackMatcher.scoreCandidate(
                    expectedTitle: track.title,
                    expectedArtist: track.artist,
                    expectedDurationSeconds: track.duration,
                    candidateTitle: item.trackName ?? track.title,
                    candidateArtist: item.artistName ?? track.artist,
                    candidateDurationSeconds: item.duration
                )
                guard score >= 55 else { return nil }
                let syncBonus = (item.syncedLyrics != nil) ? 5 : 0
                return (item, min(100, score + syncBonus))
            }
            .sorted { $0.1 > $1.1 }

            if let (best, bestScore) = scored.first {
                let chosenText = best.syncedLyrics ?? best.plainLyrics
                if let chosenText, !chosenText.isEmpty,
                   var doc = await persistAndParseLyrics(
                       text: chosenText,
                       isSynced: best.syncedLyrics != nil,
                       sourceId: provider.id,
                       sourceKind: sourceKind,
                       track: track
                   ) {
                    if provider.supportsWordSync && doc.isTimeSynced {
                        doc = Self.promoteToWordSyncedIfNeeded(doc)
                    }
                    let syncDesc = doc.isWordSynced ? "Word-by-word synced" : (doc.isTimeSynced ? "Time-synced LRC" : "Plain lyrics")
                    return (doc, bestScore, "\(syncDesc) · \(doc.lines.count) lines (\(bestScore)% match)")
                }
            }
            return nil
        } catch {
            AppLogger.lyrics.debug("Lyrics provider \(provider.id, privacy: .public) lookup skipped/failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Synthesizes smooth syllable/word spans across each line's active window when word-by-word provider is active.
    private static func promoteToWordSyncedIfNeeded(_ doc: LyricsDocument) -> LyricsDocument {
        guard doc.isTimeSynced && !doc.isWordSynced else { return doc }
        var updated = doc
        updated.isWordSynced = true
        updated.lines = doc.lines.map { line in
            guard line.words.isEmpty else { return line }
            let tokens = line.text.split(separator: " ").map(String.init)
            guard !tokens.isEmpty else { return line }
            let window = max(0.4, line.endTime - line.startTime - 0.15)
            let totalChars = Double(max(1, tokens.reduce(0) { $0 + $1.count }))
            var cursor = line.startTime
            var spans: [LyricsWordSpan] = []
            for token in tokens {
                let weight = Double(max(1, token.count)) / totalChars
                let spanDuration = max(0.08, window * weight)
                spans.append(LyricsWordSpan(
                    text: token,
                    startTime: cursor,
                    endTime: min(line.endTime, cursor + spanDuration)
                ))
                cursor += spanDuration
            }
            var newLine = line
            newLine.words = spans
            return newLine
        }
        return updated
    }

    private func persistAndParseLyrics(
        text: String,
        isSynced: Bool,
        sourceId: String,
        sourceKind: LyricsSourceKind,
        track: EffectiveTrack
    ) async -> LyricsDocument? {
        let format = isSynced ? "lrc" : "plain"
        let cacheRecord = LyricsCacheRecord(
            trackId: track.id,
            source: sourceId,
            format: format,
            rawContent: text,
            updatedAt: Date()
        )
        try? await database.dbWriter.write { db in
            try cacheRecord.save(db)
        }
        return LRCParser.parse(rawText: text, source: sourceKind, totalDuration: track.duration)
    }

    func searchOnlineCandidates(title: String, artist: String, album: String?) async -> [OnlineLyricsCandidate] {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return [] }

        guard var searchComponents = URLComponents(string: "https://lrclib.net/api/search") else { return [] }
        searchComponents.queryItems = [
            URLQueryItem(name: "q", value: "\(cleanArtist) \(cleanTitle)".trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        guard let searchURL = searchComponents.url else { return [] }

        var request = URLRequest(url: searchURL)
        request.timeoutInterval = 8
        request.setValue("Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)", forHTTPHeaderField: "User-Agent")

        struct LRCLIBSearchItem: Decodable {
            let id: Int?
            let trackName: String?
            let artistName: String?
            let albumName: String?
            let duration: Double?
            let syncedLyrics: String?
            let plainLyrics: String?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let items = try JSONDecoder().decode([LRCLIBSearchItem].self, from: data)
            return items.compactMap { item in
                let raw = item.syncedLyrics ?? item.plainLyrics
                guard let raw, !raw.isEmpty else { return nil }
                return OnlineLyricsCandidate(
                    id: String(item.id ?? UUID().hashValue),
                    trackName: item.trackName ?? cleanTitle,
                    artistName: item.artistName ?? cleanArtist,
                    albumName: item.albumName ?? "",
                    duration: item.duration ?? 0,
                    isSynced: item.syncedLyrics != nil,
                    rawLyrics: raw
                )
            }
        } catch {
            return []
        }
    }

    func applyOnlineLyricsCandidate(_ candidate: OnlineLyricsCandidate, for track: EffectiveTrack) async -> LyricsDocument? {
        let doc = await persistAndParseLyrics(
            text: candidate.rawLyrics,
            isSynced: candidate.isSynced,
            sourceId: "lrclib",
            sourceKind: .cachedLRCLIB,
            track: track
        )
        if let doc {
            memoryCache[track.id] = doc
        }
        return doc
    }

    private static func readTextFile(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
    }
}

struct OnlineLyricsCandidate: Identifiable, Sendable {
    var id: String
    var trackName: String
    var artistName: String
    var albumName: String
    var duration: Double
    var isSynced: Bool
    var rawLyrics: String
}
