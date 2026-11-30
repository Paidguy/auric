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
    var isInstrumental: Bool = false

    static func instrumental(source: LyricsSourceKind = .lrclib) -> LyricsDocument {
        LyricsDocument(
            source: source,
            isTimeSynced: false,
            isWordSynced: false,
            isEstimatedTiming: false,
            lines: [],
            isInstrumental: true
        )
    }

    /// Computes the active lyric line index using O(log n) binary search with hardware output latency
    /// compensation and a slight visual anticipation lead (+0.08s) so spring scroll animations land on the vocal beat.
    func activeLineIndex(
        at playbackTime: TimeInterval,
        syncOffset: TimeInterval = 0,
        outputLatency: TimeInterval = 0
    ) -> Int? {
        guard !lines.isEmpty, isTimeSynced else { return nil }
        let compensatedTime = playbackTime - min(0.45, max(0, outputLatency)) + syncOffset + 0.08

        if compensatedTime < lines[0].startTime - 0.12 {
            return nil
        }

        var low = 0
        var high = lines.count - 1
        var best: Int? = nil

        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].startTime <= compensatedTime + 0.04 {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }

    /// Returns `(lineIndex, progress)` when playback is currently inside an instrumental intro or interlude gap before `lines[lineIndex]`.
    func activeInstrumentalGap(
        at playbackTime: TimeInterval,
        syncOffset: TimeInterval = 0,
        outputLatency: TimeInterval = 0
    ) -> (targetLineIndex: Int, progress: Double)? {
        guard !lines.isEmpty, isTimeSynced else { return nil }
        let t = playbackTime - min(0.45, max(0, outputLatency)) + syncOffset

        // Intro instrumental gap before first line
        let first = lines[0]
        if first.hasPrecedingInstrumentalGap, t >= 0.15, t < first.startTime - 0.18 {
            let span = max(1.0, first.startTime)
            return (0, min(1.0, max(0.0, t / span)))
        }

        // Mid-song instrumental interlude gap
        if let currentIdx = activeLineIndex(at: playbackTime, syncOffset: syncOffset, outputLatency: outputLatency) {
            let nextIdx = currentIdx + 1
            if nextIdx < lines.count {
                let nextLine = lines[nextIdx]
                if nextLine.hasPrecedingInstrumentalGap {
                    let gapStart = max(lines[currentIdx].endTime, nextLine.precedingGapStart)
                    if t >= gapStart + 0.35 && t < nextLine.startTime - 0.20 {
                        let span = max(1.0, nextLine.startTime - gapStart)
                        let prog = min(1.0, max(0.0, (t - gapStart) / span))
                        return (nextIdx, prog)
                    }
                }
            }
        }
        return nil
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

// MARK: - Automatic Lyrics Manager (1. Embedded Tag -> 2. Local Sidecar .lrc / .ttml -> 3. SQLite Cache -> 4. LRCLIB v1 API -> 5. Unavailable / Instrumental)

actor DefaultLyricsManager: LyricsProvider {
    static let shared = DefaultLyricsManager()

    private static let instrumentalMarker = "__INSTRUMENTAL__"
    private static let negativeCacheMarker = "__NONE__"
    private static let negativeCacheTTL: TimeInterval = 7 * 24 * 3600

    private let database: AppDatabase
    private var memoryCache: [Int64: LyricsDocument] = [:]
    private var lastNetworkRequestTime: Date = .distantPast
    private var rateLimitRetryAfterDate: Date = .distantPast

    init(database: AppDatabase = .shared) {
        self.database = database
    }

    func clearCache() {
        memoryCache.removeAll()
    }

    nonisolated func syncOffset(forTrackId trackId: Int64) -> TimeInterval {
        UserDefaults.standard.double(forKey: "auric.lyricsOffset.\(trackId)")
    }

    nonisolated func setSyncOffset(_ offset: TimeInterval, forTrackId trackId: Int64) {
        let clamped = (max(-5.0, min(5.0, offset)) * 20).rounded() / 20
        if abs(clamped) < 0.01 {
            UserDefaults.standard.removeObject(forKey: "auric.lyricsOffset.\(trackId)")
        } else {
            UserDefaults.standard.set(clamped, forKey: "auric.lyricsOffset.\(trackId)")
        }
    }

    func reloadLyrics(
        for track: EffectiveTrack,
        fileURL: URL?
    ) async -> LyricsDocument? {
        memoryCache.removeValue(forKey: track.id)
        _ = try? await database.dbWriter.write { db in
            try LyricsCacheRecord.deleteOne(db, key: track.id)
        }
        return await resolveLyrics(for: track, fileURL: fileURL)
    }

    func resolveLyrics(
        for track: EffectiveTrack,
        fileURL: URL?
    ) async -> LyricsDocument? {
        if let cached = memoryCache[track.id] {
            return cached
        }

        // Priority 1: Embedded lyrics in the audio file metadata
        if let embedded = track.raw.embeddedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines),
           !embedded.isEmpty,
           let doc = parseAutoDetectingFormat(rawText: embedded, source: .embedded, totalDuration: track.duration) {
            memoryCache[track.id] = doc
            return doc
        }

        // Priority 2: Associated local .lrc / .ttml sidecar files next to the audio file
        if let fileURL {
            if let sidecarDoc = resolveSidecarFile(for: fileURL, totalDuration: track.duration) {
                memoryCache[track.id] = sidecarDoc
                return sidecarDoc
            }
        }

        // Priority 3: Cached previously retrieved lyrics in SQLite
        if let cachedRow = try? await database.dbWriter.read({ db in
            try LyricsCacheRecord.fetchOne(db, key: track.id)
        }) {
            let cachedSource = LyricsSourceKind(rawValue: cachedRow.source) ?? .lrclib
            if cachedRow.rawContent == Self.instrumentalMarker || cachedRow.format == "instrumental" {
                let doc = LyricsDocument.instrumental(source: cachedSource)
                memoryCache[track.id] = doc
                return doc
            }
            if cachedRow.rawContent == Self.negativeCacheMarker || cachedRow.format == "none" {
                if Date().timeIntervalSince(cachedRow.updatedAt) < Self.negativeCacheTTL {
                    return nil
                }
            } else if let doc = parseAutoDetectingFormat(
                rawText: cachedRow.rawContent,
                source: cachedSource,
                totalDuration: track.duration
            ) {
                memoryCache[track.id] = doc
                return doc
            }
        }

        // Priority 4: LRCLIB v1 API (/api/get then /api/search)
        let onlineEnabled = (UserDefaults.standard.object(forKey: "auric.onlineLyricsEnabled") as? Bool) ?? true
        guard onlineEnabled else { return nil }

        let lookupOutcome = await fetchOnlineLRCLIBLyrics(for: track)
        switch lookupOutcome {
        case .lyrics(let fetchedRaw):
            if let doc = parseAutoDetectingFormat(rawText: fetchedRaw, source: .lrclib, totalDuration: track.duration),
               !doc.lines.isEmpty {
                memoryCache[track.id] = doc
                let record = LyricsCacheRecord(
                    trackId: track.id,
                    source: LyricsSourceKind.lrclib.rawValue,
                    format: doc.isTimeSynced ? "lrc" : "plain",
                    rawContent: fetchedRaw,
                    updatedAt: Date()
                )
                try? await database.dbWriter.write { db in
                    try record.save(db)
                }
                return doc
            }
        case .instrumental:
            let doc = LyricsDocument.instrumental(source: .lrclib)
            memoryCache[track.id] = doc
            let record = LyricsCacheRecord(
                trackId: track.id,
                source: LyricsSourceKind.lrclib.rawValue,
                format: "instrumental",
                rawContent: Self.instrumentalMarker,
                updatedAt: Date()
            )
            try? await database.dbWriter.write { db in
                try record.save(db)
            }
            return doc
        case .notFound:
            let record = LyricsCacheRecord(
                trackId: track.id,
                source: LyricsSourceKind.none.rawValue,
                format: "none",
                rawContent: Self.negativeCacheMarker,
                updatedAt: Date()
            )
            try? await database.dbWriter.write { db in
                try record.save(db)
            }
        case .transientError:
            break
        }

        // Priority 5: Proper unavailable state (nil)
        return nil
    }

    private func resolveSidecarFile(for audioURL: URL, totalDuration: TimeInterval) -> LyricsDocument? {
        let fm = FileManager.default
        let baseName = audioURL.deletingPathExtension().lastPathComponent
        let folderURL = audioURL.deletingLastPathComponent()
        let candidateFolders = [
            folderURL,
            folderURL.appendingPathComponent("Lyrics", isDirectory: true),
            folderURL.appendingPathComponent("lyrics", isDirectory: true)
        ]

        for dir in candidateFolders {
            for ext in ["ttml", "TTML"] {
                let candidate = dir.appendingPathComponent(baseName).appendingPathExtension(ext)
                if fm.fileExists(atPath: candidate.path),
                   let data = try? Data(contentsOf: candidate),
                   let doc = TTMLParser.parse(data: data, source: .sidecarTTML, totalDuration: totalDuration),
                   !doc.lines.isEmpty {
                    return doc
                }
            }
            for ext in ["lrc", "LRC"] {
                let candidate = dir.appendingPathComponent(baseName).appendingPathExtension(ext)
                if fm.fileExists(atPath: candidate.path),
                   let content = Self.readTextFile(at: candidate),
                   let doc = LRCParser.parse(rawText: content, source: .sidecarLRC, totalDuration: totalDuration),
                   !doc.lines.isEmpty {
                    return doc
                }
            }
        }
        return nil
    }

    private struct LRCLIBEntry: Decodable {
        let id: Int?
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    private enum LRCLIBLookupOutcome {
        case lyrics(String)
        case instrumental
        case notFound
        case transientError
    }

    private func fetchOnlineLRCLIBLyrics(for track: EffectiveTrack) async -> LRCLIBLookupOutcome {
        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.lowercased() != "unknown title" else { return .transientError }

        if Date() < rateLimitRetryAfterDate {
            return .transientError
        }

        // Polite rate limit spacing
        let elapsed = Date().timeIntervalSince(lastNetworkRequestTime)
        if elapsed < 0.25 {
            try? await Task.sleep(nanoseconds: UInt64((0.25 - elapsed) * 1_000_000_000))
        }
        lastNetworkRequestTime = Date()

        // Step A: Primary exact match via GET https://lrclib.net/api/get
        var getComponents = URLComponents(string: "https://lrclib.net/api/get")
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !track.album.isEmpty && track.album.lowercased() != "unknown album" {
            queryItems.append(URLQueryItem(name: "album_name", value: track.album))
        }
        if track.duration > 1 {
            queryItems.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))))
        }
        getComponents?.queryItems = queryItems

        if let getURL = getComponents?.url {
            let (getData, getStatus) = await performLyricsGET(url: getURL)
            if let data = getData,
               let entry = try? JSONDecoder().decode(LRCLIBEntry.self, from: data) {
                if let synced = entry.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !synced.isEmpty {
                    return .lyrics(synced)
                }
                if let plain = entry.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
                    return .lyrics(plain)
                }
                if entry.instrumental == true {
                    return .instrumental
                }
            } else if getStatus == nil {
                return .transientError
            }
        }

        // Step B: Fallback search via GET https://lrclib.net/api/search
        var searchComponents = URLComponents(string: "https://lrclib.net/api/search")
        searchComponents?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        guard let searchURL = searchComponents?.url else {
            return .transientError
        }
        let (searchData, searchStatus) = await performLyricsGET(url: searchURL)
        guard let data = searchData else {
            return searchStatus == 404 ? .notFound : .transientError
        }
        guard let candidates = try? JSONDecoder().decode([LRCLIBEntry].self, from: data) else {
            return .transientError
        }
        guard !candidates.isEmpty else {
            return .notFound
        }

        var bestSynced: (score: Int, text: String)?
        var bestPlain: (score: Int, text: String)?
        var bestInstrumentalScore = 0

        for cand in candidates {
            let score = TrackIdentityMatcher.scoreCandidate(
                expectedTitle: title,
                expectedArtist: artist,
                expectedDurationSeconds: track.duration,
                candidateTitle: cand.trackName ?? "",
                candidateArtist: cand.artistName ?? "",
                candidateDurationSeconds: cand.duration
            )
            guard score >= 55 else { continue }

            if cand.instrumental == true {
                bestInstrumentalScore = max(bestInstrumentalScore, score)
                continue
            }

            if let synced = cand.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !synced.isEmpty {
                if bestSynced == nil || score > bestSynced!.score {
                    bestSynced = (score, synced)
                }
            } else if let plain = cand.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
                if bestPlain == nil || score > bestPlain!.score {
                    bestPlain = (score, plain)
                }
            }
        }

        if let synced = bestSynced?.text {
            return .lyrics(synced)
        }
        if let plain = bestPlain?.text {
            return .lyrics(plain)
        }
        if bestInstrumentalScore >= 80 {
            return .instrumental
        }
        return .notFound
    }

    private func performLyricsGET(url: URL) async -> (Data?, Int?) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 6.0
        request.setValue("AuricHiFiPlayer/1.0 (https://github.com/paidguy/auric)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else {
            return (nil, nil)
        }

        if http.statusCode == 429 {
            let retrySeconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 15.0
            rateLimitRetryAfterDate = Date().addingTimeInterval(max(5.0, min(120.0, retrySeconds)))
            return (nil, 429)
        }

        guard (200 ... 299).contains(http.statusCode) else {
            return (nil, http.statusCode)
        }
        return (data, http.statusCode)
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

    private static func readTextFile(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
    }
}
