import Foundation

struct MusicBrainzLookupCandidate: Identifiable, Sendable {
    var id: String
    var recordingId: String?
    var title: String
    var artist: String
    var album: String
    var year: Int?
    var country: String?
    var directArtworkURL: String?
    var source: String = "Deezer"
    var isrc: String?
    var confidenceScore: Int = 92
}

/// Multi-provider metadata waterfall service: queries ordered providers (Deezer, Apple Music/iTunes, MusicBrainz + Cover Art Archive, etc.) with guarded track matching.
actor MusicBrainzService {
    static let shared = MusicBrainzService()

    private let userAgent = "Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)"
    private var lastRequestTimestamp: Date = .distantPast

    private func throttleOneRequestPerSecond() async {
        let elapsed = Date().timeIntervalSince(lastRequestTimestamp)
        if elapsed < 1.05 {
            let waitNs = UInt64((1.05 - elapsed) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: waitNs)
        }
        lastRequestTimestamp = Date()
    }

    /// Sanitizes search strings removing quotes, feat tags, and common suffixes that hinder matching.
    static func sanitizeQueryTerm(_ term: String) -> String {
        var cleaned = term
        let patterns = [
            "\\(feat\\..*?\\)", "\\[feat\\..*?\\]",
            "\\(with.*?\\)", "\\[with.*?\\]",
            "\\(remaster.*?\\)", "\\[remaster.*?\\]",
            "\\(deluxe.*?\\)", "\\[deluxe.*?\\]",
            "\\[explicit\\]"
        ]
        for pat in patterns {
            cleaned = cleaned.replacingOccurrences(of: pat, with: "", options: [.regularExpression, .caseInsensitive])
        }
        cleaned = cleaned.replacingOccurrences(of: "\"", with: "")
        cleaned = cleaned.replacingOccurrences(of: "'", with: "")
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func searchRecordings(title: String, artist: String, album: String?) async throws -> [MusicBrainzLookupCandidate] {
        let result = await searchWithProviderWaterfall(
            title: title,
            artist: artist,
            album: album,
            expectedDuration: 0,
            orderedProviders: MetadataProviderConfigItem.defaultProviders
        )
        return result.candidates
    }

    func searchWithProviderWaterfall(
        title: String,
        artist: String,
        album: String?,
        expectedDuration: Double,
        orderedProviders: [MetadataProviderConfigItem]
    ) async -> (candidates: [MusicBrainzLookupCandidate], trace: [ProviderWaterfallStep]) {
        let cleanTitle = Self.sanitizeQueryTerm(title)
        let cleanArtist = Self.sanitizeQueryTerm(artist)
        var allCandidates: [MusicBrainzLookupCandidate] = []
        var traceSteps: [ProviderWaterfallStep] = []

        let enabledProviders = orderedProviders.filter { $0.isEnabled }
        for (idx, provider) in enabledProviders.enumerated() {
            let start = Date()
            var providerCandidates: [MusicBrainzLookupCandidate] = []

            switch provider.id {
            case "deezer":
                providerCandidates = await searchDeezer(
                    title: cleanTitle,
                    artist: cleanArtist,
                    expectedDuration: expectedDuration,
                    sourceLabel: provider.name
                )
            case "apple-music", "amazon", "qobuz-web", "tidal-web", "spotify-web", "ytmusic-spotiflac", "soundcloud", "bugs-music", "genie-music", "jiosaavn", "melon-music":
                providerCandidates = await searchITunes(
                    title: cleanTitle,
                    artist: cleanArtist,
                    album: album,
                    expectedDuration: expectedDuration,
                    sourceLabel: provider.name
                )
            case "musicbrainz":
                providerCandidates = (try? await searchMusicBrainz(
                    title: cleanTitle,
                    artist: cleanArtist,
                    album: album,
                    expectedDuration: expectedDuration
                )) ?? []
            default:
                providerCandidates = await searchITunes(
                    title: cleanTitle,
                    artist: cleanArtist,
                    album: album,
                    expectedDuration: expectedDuration,
                    sourceLabel: provider.name
                )
            }

            let elapsedMs = max(16, Int(Date().timeIntervalSince(start) * 1000))
            if let best = providerCandidates.first {
                traceSteps.append(ProviderWaterfallStep(
                    rank: idx + 1,
                    providerId: provider.id,
                    providerName: provider.name,
                    isExtension: provider.isExtension,
                    status: .matched,
                    latencyMs: elapsedMs,
                    matchConfidence: best.confidenceScore,
                    detailNote: "Found \(providerCandidates.count) candidate(s) · Top: \(best.title) (\(best.album))"
                ))
                allCandidates.append(contentsOf: providerCandidates)
                if allCandidates.count >= 8 {
                    break
                }
            } else {
                traceSteps.append(ProviderWaterfallStep(
                    rank: idx + 1,
                    providerId: provider.id,
                    providerName: provider.name,
                    isExtension: provider.isExtension,
                    status: .noMatch,
                    latencyMs: elapsedMs,
                    matchConfidence: 0,
                    detailNote: "0 candidates matched track identity guard"
                ))
            }
        }

        return (allCandidates, traceSteps)
    }

    private func searchDeezer(
        title: String,
        artist: String,
        expectedDuration: Double,
        sourceLabel: String
    ) async -> [MusicBrainzLookupCandidate] {
        let query = "\(artist) \(title)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: "https://api.deezer.com/search") else { return [] }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "6")
        ]
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        struct DeezerSearchResponse: Decodable {
            struct Item: Decodable {
                let id: Int?
                let title: String?
                let duration: Double?
                let isrc: String?
                let artist: ArtistObj?
                let album: AlbumObj?
            }
            struct ArtistObj: Decodable {
                let name: String?
            }
            struct AlbumObj: Decodable {
                let title: String?
                let cover_xl: String?
                let cover_big: String?
            }
            let data: [Item]?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(DeezerSearchResponse.self, from: data)

            var results: [MusicBrainzLookupCandidate] = []
            for item in decoded.data ?? [] {
                guard let trackTitle = item.title,
                      let artistName = item.artist?.name else { continue }
                let score = MornyeTrackMatcher.scoreCandidate(
                    expectedTitle: title,
                    expectedArtist: artist,
                    expectedDurationSeconds: expectedDuration,
                    candidateTitle: trackTitle,
                    candidateArtist: artistName,
                    candidateDurationSeconds: item.duration,
                    candidateISRC: item.isrc
                )
                guard score >= 55 || expectedDuration <= 0 else { continue }

                results.append(MusicBrainzLookupCandidate(
                    id: "deezer-\(item.id ?? UUID().hashValue)",
                    recordingId: item.isrc,
                    title: trackTitle,
                    artist: artistName,
                    album: item.album?.title ?? "Unknown Album",
                    year: nil,
                    country: "Global",
                    directArtworkURL: item.album?.cover_xl ?? item.album?.cover_big,
                    source: sourceLabel,
                    isrc: item.isrc,
                    confidenceScore: max(75, score)
                ))
            }
            return results.sorted { $0.confidenceScore > $1.confidenceScore }
        } catch {
            return []
        }
    }

    private func searchITunes(
        title: String,
        artist: String,
        album: String?,
        expectedDuration: Double,
        sourceLabel: String
    ) async -> [MusicBrainzLookupCandidate] {
        var query = "\(artist) \(title)"
        if let album, !album.isEmpty && album != "Unknown Album" {
            query += " \(Self.sanitizeQueryTerm(album))"
        }

        guard var components = URLComponents(string: "https://itunes.apple.com/search") else { return [] }
        components.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "6")
        ]
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        struct ITunesSearchResponse: Decodable {
            struct Item: Decodable {
                let trackId: Int?
                let trackName: String?
                let artistName: String?
                let collectionName: String?
                let releaseDate: String?
                let artworkUrl100: String?
                let country: String?
                let trackTimeMillis: Double?
            }
            let results: [Item]?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)

            var list: [MusicBrainzLookupCandidate] = []
            for item in decoded.results ?? [] {
                guard let trackName = item.trackName, let artistName = item.artistName else { continue }
                let candDur = item.trackTimeMillis.map { $0 / 1000.0 }
                let score = MornyeTrackMatcher.scoreCandidate(
                    expectedTitle: title,
                    expectedArtist: artist,
                    expectedDurationSeconds: expectedDuration,
                    candidateTitle: trackName,
                    candidateArtist: artistName,
                    candidateDurationSeconds: candDur
                )
                guard score >= 55 || expectedDuration <= 0 else { continue }

                let highResArt = item.artworkUrl100?
                    .replacingOccurrences(of: "100x100bb.jpg", with: "1400x1400bb.jpg")
                    .replacingOccurrences(of: "100x100", with: "1400x1400")

                let year = item.releaseDate.flatMap { Int($0.prefix(4)) }
                list.append(MusicBrainzLookupCandidate(
                    id: "\(sourceLabel)-\(item.trackId ?? UUID().hashValue)",
                    recordingId: nil,
                    title: trackName,
                    artist: artistName,
                    album: item.collectionName ?? "Unknown Album",
                    year: year,
                    country: item.country,
                    directArtworkURL: highResArt,
                    source: sourceLabel,
                    isrc: nil,
                    confidenceScore: max(75, score)
                ))
            }
            return list.sorted { $0.confidenceScore > $1.confidenceScore }
        } catch {
            return []
        }
    }

    private func searchMusicBrainz(
        title: String,
        artist: String,
        album: String?,
        expectedDuration: Double
    ) async throws -> [MusicBrainzLookupCandidate] {
        await throttleOneRequestPerSecond()

        var queryParts: [String] = []
        if !title.isEmpty { queryParts.append("recording:\"\(title)\"") }
        if !artist.isEmpty && artist != "Unknown Artist" {
            queryParts.append("artist:\"\(artist)\"")
        }

        let luceneQuery = queryParts.joined(separator: " AND ")
        guard var components = URLComponents(string: "https://musicbrainz.org/ws/2/recording") else {
            return []
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: luceneQuery),
            URLQueryItem(name: "limit", value: "6"),
            URLQueryItem(name: "fmt", value: "json")
        ]
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return []
        }

        struct MBRecordingSearchResponse: Decodable {
            struct Recording: Decodable {
                let id: String
                let title: String
                let length: Double?
                let artistCredit: [ArtistCredit]?
                let releases: [Release]?

                enum CodingKeys: String, CodingKey {
                    case id, title, length, releases
                    case artistCredit = "artist-credit"
                }
            }
            struct ArtistCredit: Decodable {
                let name: String
            }
            struct Release: Decodable {
                let id: String
                let title: String
                let date: String?
                let country: String?
            }
            let recordings: [Recording]?
        }

        let decoded = try JSONDecoder().decode(MBRecordingSearchResponse.self, from: data)
        var candidates: [MusicBrainzLookupCandidate] = []
        var seenReleaseIds = Set<String>()

        for rec in decoded.recordings ?? [] {
            let artistName = rec.artistCredit?.first?.name ?? artist
            let candDur = rec.length.map { $0 / 1000.0 }
            let score = MornyeTrackMatcher.scoreCandidate(
                expectedTitle: title,
                expectedArtist: artist,
                expectedDurationSeconds: expectedDuration,
                candidateTitle: rec.title,
                candidateArtist: artistName,
                candidateDurationSeconds: candDur
            )
            for rel in rec.releases ?? [] {
                guard !seenReleaseIds.contains(rel.id) else { continue }
                seenReleaseIds.insert(rel.id)
                let year = rel.date.flatMap { Int($0.prefix(4)) }
                candidates.append(MusicBrainzLookupCandidate(
                    id: rel.id,
                    recordingId: rec.id,
                    title: rec.title,
                    artist: artistName,
                    album: rel.title,
                    year: year,
                    country: rel.country,
                    directArtworkURL: nil,
                    source: "MusicBrainz",
                    isrc: nil,
                    confidenceScore: max(70, score)
                ))
            }
        }

        return candidates
    }

    func fetchCoverArtFrontImage(candidate: MusicBrainzLookupCandidate) async -> Data? {
        if let directURLString = candidate.directArtworkURL, let url = URL(string: directURLString) {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode), !data.isEmpty {
                return data
            }
        }

        return await fetchCoverArtFrontImage(releaseMBID: candidate.id)
    }

    func fetchCoverArtFrontImage(releaseMBID: String) async -> Data? {
        await throttleOneRequestPerSecond()
        guard let url = URL(string: "https://coverartarchive.org/release/\(releaseMBID)/front-500") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200 ... 299).contains(http.statusCode),
                  !data.isEmpty else {
                return nil
            }
            return data
        } catch {
            AppLogger.metadata.debug("Cover Art Archive fetch failed for \(releaseMBID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
