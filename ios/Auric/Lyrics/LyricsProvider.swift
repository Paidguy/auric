import Foundation
import GRDB

enum LyricsSourceKind: String, Codable, Sendable {
    case sidecarTTML = "Sidecar .ttml"
    case sidecarLRC = "Sidecar .lrc"
    case embedded = "Embedded Tag"
    case lrclib = "Online Lyrics"
    case none = "None"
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
        guard !lines.isEmpty, isTimeSynced else { return nil }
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

protocol LyricsProvider: Sendable {
    func resolveLyrics(
        for track: EffectiveTrack,
        fileURL: URL?
    ) async -> LyricsDocument?
}

// MARK: - Track Identity Matching Helper

enum TrackIdentityMatcher {
    private static let versionKeywords: [String] = [
        "remix", "mix", "live", "acoustic", "instrumental", "karaoke",
        "sped up", "slowed", "reverb", "edit", "vip", "dub", "demo", "unplugged"
    ]

    static func normalizeTitle(_ rawTitle: String) -> (baseTitle: String, versionToken: String) {
        var working = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        if let dashRange = working.range(of: " - ", options: .backwards) {
            let suffix = String(working[dashRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerSuffix = suffix.lowercased()
            if versionKeywords.contains(where: { lowerSuffix.contains($0) }) {
                working = String(working[..<dashRange.lowerBound]) + " (\(suffix))"
            }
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

                let isNonIdentity =
                    lowerInner.hasPrefix("feat.") ||
                    lowerInner.hasPrefix("feat ") ||
                    lowerInner.hasPrefix("ft.") ||
                    lowerInner.hasPrefix("ft ") ||
                    lowerInner.hasPrefix("from ") ||
                    lowerInner.hasPrefix("explicit") ||
                    (lowerInner.contains("remaster") && !versionKeywords.contains(where: { lowerInner.contains($0) }))

                if isNonIdentity {
                    working = (working as NSString).replacingCharacters(in: match.range, with: "")
                } else if versionKeywords.contains(where: { lowerInner.contains($0) }) {
                    extractedVersions.insert(collapseAlphanumeric(lowerInner), at: 0)
                    working = (working as NSString).replacingCharacters(in: match.range, with: "")
                }
            }
        }

        return (collapseAlphanumeric(working.lowercased()), extractedVersions.joined(separator: " "))
    }

    static func scoreCandidate(
        expectedTitle: String,
        expectedArtist: String,
        expectedDurationSeconds: Double,
        candidateTitle: String,
        candidateArtist: String,
        candidateDurationSeconds: Double?
    ) -> Int {
        if let candDur = candidateDurationSeconds, expectedDurationSeconds > 60, candDur > 0 && candDur <= 35 {
            return 0
        }

        let lhs = normalizeTitle(expectedTitle)
        let rhs = normalizeTitle(candidateTitle)
        let artistMatch = artistNamesMatch(expectedArtist, candidateArtist)

        guard !lhs.baseTitle.isEmpty, lhs.baseTitle == rhs.baseTitle, artistMatch else {
            return 0
        }

        guard lhs.versionToken == rhs.versionToken else {
            return 55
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
                return 0
            }
        }
        return min(99, score)
    }

    private static func artistNamesMatch(_ expectedArtists: String, _ candidateArtists: String) -> Bool {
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

    private static func splitArtists(_ rawArtists: String) -> [String] {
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

// MARK: - Automatic Lyrics Manager (Sidecar .ttml / .lrc -> Embedded Tag -> Local Cache -> LRCLIB Fallback)

actor DefaultLyricsManager: LyricsProvider {
    static let shared = DefaultLyricsManager()

    private let database: AppDatabase
    private var memoryCache: [Int64: LyricsDocument] = [:]
    private var lastNetworkRequestTime: Date = .distantPast

    init(database: AppDatabase = .shared) {
        self.database = database
    }

    func clearCache() {
        memoryCache.removeAll()
    }

    func resolveLyrics(
        for track: EffectiveTrack,
        fileURL: URL?
    ) async -> LyricsDocument? {
        if let cached = memoryCache[track.id] {
            return cached
        }

        // 1. Local sidecar .ttml or .lrc next to the audio file
        if let fileURL {
            let baseURL = fileURL.deletingPathExtension()

            let ttmlURL = baseURL.appendingPathExtension("ttml")
            if FileManager.default.fileExists(atPath: ttmlURL.path),
               let data = try? Data(contentsOf: ttmlURL),
               let doc = TTMLParser.parse(data: data, source: .sidecarTTML, totalDuration: track.duration),
               !doc.lines.isEmpty {
                memoryCache[track.id] = doc
                return doc
            }

            let lrcURL = baseURL.appendingPathExtension("lrc")
            if FileManager.default.fileExists(atPath: lrcURL.path),
               let content = Self.readTextFile(at: lrcURL),
               let doc = LRCParser.parse(rawText: content, source: .sidecarLRC, totalDuration: track.duration),
               !doc.lines.isEmpty {
                memoryCache[track.id] = doc
                return doc
            }
        }

        // 2. Embedded lyrics tag in audio file metadata
        if let embedded = track.raw.embeddedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines),
           !embedded.isEmpty,
           let doc = parseAutoDetectingFormat(rawText: embedded, source: .embedded, totalDuration: track.duration) {
            memoryCache[track.id] = doc
            return doc
        }

        // 3. Local SQLite cache
        if let cachedRow = try? await database.dbWriter.read({ db in
            try LyricsCacheRecord.fetchOne(db, key: track.id)
        }),
           let doc = parseAutoDetectingFormat(
               rawText: cachedRow.rawContent,
               source: .lrclib,
               totalDuration: track.duration
           ) {
            memoryCache[track.id] = doc
            return doc
        }

        // 4. Automatic online lyrics lookup via LRCLIB
        if let fetched = await fetchOnlineLyrics(for: track) {
            memoryCache[track.id] = fetched
            return fetched
        }

        return nil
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

    private func fetchOnlineLyrics(for track: EffectiveTrack) async -> LyricsDocument? {
        let elapsed = Date().timeIntervalSince(lastNetworkRequestTime)
        if elapsed < 0.45 {
            try? await Task.sleep(nanoseconds: UInt64((0.45 - elapsed) * 1_000_000_000))
        }
        lastNetworkRequestTime = Date()

        let cleanTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = track.artist.replacingOccurrences(of: "Unknown Artist", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }

        struct LRCLIBResponse: Decodable {
            let trackName: String?
            let artistName: String?
            let syncedLyrics: String?
            let plainLyrics: String?
            let duration: Double?
        }

        let userAgent = "Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)"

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
                    if let text, !text.isEmpty {
                        return await persistAndParseLyrics(
                            text: text,
                            isSynced: decoded.syncedLyrics != nil,
                            track: track
                        )
                    }
                }
            }
        }

        guard var searchComponents = URLComponents(string: "https://lrclib.net/api/search") else { return nil }
        searchComponents.queryItems = [
            URLQueryItem(name: "q", value: "\(cleanArtist) \(cleanTitle)".trimmingCharacters(in: .whitespacesAndNewlines))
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
                let score = TrackIdentityMatcher.scoreCandidate(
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

            if let (best, _) = scored.first, let chosenText = best.syncedLyrics ?? best.plainLyrics, !chosenText.isEmpty {
                return await persistAndParseLyrics(
                    text: chosenText,
                    isSynced: best.syncedLyrics != nil,
                    track: track
                )
            }
            return nil
        } catch {
            AppLogger.lyrics.debug("Online lyrics lookup skipped: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func persistAndParseLyrics(
        text: String,
        isSynced: Bool,
        track: EffectiveTrack
    ) async -> LyricsDocument? {
        let format = isSynced ? "lrc" : "plain"
        let cacheRecord = LyricsCacheRecord(
            trackId: track.id,
            source: "lrclib",
            format: format,
            rawContent: text,
            updatedAt: Date()
        )
        try? await database.dbWriter.write { db in
            try cacheRecord.save(db)
        }
        return LRCParser.parse(rawText: text, source: .lrclib, totalDuration: track.duration)
    }

    private static func readTextFile(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
    }
}
