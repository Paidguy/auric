import Foundation

struct MusicBrainzLookupCandidate: Identifiable, Sendable {
    var id: String
    var recordingId: String?
    var title: String
    var artist: String
    var album: String
    var year: Int?
    var directArtworkURL: String?
}

/// Online metadata and layered static album artwork lookup service (MusicBrainz Release + Cover Art Archive `front-500` + Apple iTunes catalog).
actor MusicBrainzService {
    static let shared = MusicBrainzService()

    private let userAgent = "Auric/1.0.0 (https://github.com/paidguy/Auric; com.paidguy.auric)"
    private var lastRequestTimestamp: Date = .distantPast
    private var resolvedAlbumArtworkKeys: [String: String] = [:]
    private var negativeAlbumLookups: [String: Date] = [:]
    private let negativeLookupTTL: TimeInterval = 7 * 24 * 3600

    private func throttleOneRequestPerSecond() async {
        let elapsed = Date().timeIntervalSince(lastRequestTimestamp)
        if elapsed < 1.05 {
            let waitNs = UInt64((1.05 - elapsed) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: waitNs)
        }
        lastRequestTimestamp = Date()
    }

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
        let cleanTitle = Self.sanitizeQueryTerm(title)
        let cleanArtist = Self.sanitizeQueryTerm(artist)

        let itunesResults = await searchITunes(title: cleanTitle, artist: cleanArtist, album: album)
        if !itunesResults.isEmpty {
            return itunesResults
        }

        return (try? await searchMusicBrainz(title: cleanTitle, artist: cleanArtist)) ?? []
    }

    /// Resolves and caches missing static album artwork when embedded and local folder artwork are absent.
    /// Queries MusicBrainz Release Search + Cover Art Archive (`front-500`) and iTunes high-res catalog fallback,
    /// stores the image in `ArtworkCache`, and persists the resulting `artworkKey` in SQLite.
    func resolveMissingAlbumArtworkIfNeeded(
        albumTitle: String,
        artist: String,
        trackTitle: String? = nil,
        database: AppDatabase = .shared,
        artworkCache: ArtworkCache = .shared
    ) async -> String? {
        let cleanAlbum = Self.sanitizeQueryTerm(albumTitle)
        let cleanArtist = Self.sanitizeQueryTerm(artist)

        guard !cleanAlbum.isEmpty,
              !cleanArtist.isEmpty,
              cleanAlbum.lowercased() != "unknown album",
              cleanArtist.lowercased() != "unknown artist",
              cleanArtist.lowercased() != "various artists" else {
            return nil
        }

        let cacheKey = "\(cleanArtist.lowercased())::\(cleanAlbum.lowercased())"
        if let existingKey = resolvedAlbumArtworkKeys[cacheKey] {
            return existingKey
        }
        if let failedAt = negativeAlbumLookups[cacheKey],
           Date().timeIntervalSince(failedAt) < negativeLookupTTL {
            return nil
        }

        // 1. Try MusicBrainz Release Search + Cover Art Archive front-500
        if let releaseMBIDs = try? await searchMusicBrainzReleaseMBIDs(album: cleanAlbum, artist: cleanArtist) {
            for mbid in releaseMBIDs.prefix(3) {
                if let imageData = await fetchCoverArtFrontImage(releaseMBID: mbid),
                   let storedKey = await artworkCache.storeArtworkData(imageData) {
                    resolvedAlbumArtworkKeys[cacheKey] = storedKey
                    try? database.updateResolvedArtwork(forAlbumTitle: albumTitle, artist: artist, artworkKey: storedKey)
                    return storedKey
                }
            }
        }

        // 2. Fallback to iTunes Album/Track high-res catalog artwork with strict artist + album matching
        let searchTitle = Self.sanitizeQueryTerm(trackTitle ?? cleanAlbum)
        let candidates = await searchITunes(title: searchTitle, artist: cleanArtist, album: cleanAlbum)
        for candidate in candidates {
            let candidateAlbumClean = Self.sanitizeQueryTerm(candidate.album).lowercased()
            let candidateArtistClean = Self.sanitizeQueryTerm(candidate.artist).lowercased()
            let artistMatches = candidateArtistClean.contains(cleanArtist.lowercased()) || cleanArtist.lowercased().contains(candidateArtistClean)
            let albumMatches = candidateAlbumClean.contains(cleanAlbum.lowercased()) || cleanAlbum.lowercased().contains(candidateAlbumClean)

            guard artistMatches && (albumMatches || candidates.count == 1),
                  let urlStr = candidate.directArtworkURL,
                  let url = URL(string: urlStr) else {
                continue
            }

            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               !data.isEmpty,
               let storedKey = await artworkCache.storeArtworkData(data) {
                resolvedAlbumArtworkKeys[cacheKey] = storedKey
                try? database.updateResolvedArtwork(forAlbumTitle: albumTitle, artist: artist, artworkKey: storedKey)
                return storedKey
            }
        }

        negativeAlbumLookups[cacheKey] = Date()
        return nil
    }

    private func searchMusicBrainzReleaseMBIDs(album: String, artist: String) async throws -> [String] {
        await throttleOneRequestPerSecond()

        let luceneQuery = "release:\"\(album)\" AND artist:\"\(artist)\""
        guard var components = URLComponents(string: "https://musicbrainz.org/ws/2/release") else {
            return []
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: luceneQuery),
            URLQueryItem(name: "limit", value: "5"),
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

        struct MBReleaseSearchResponse: Decodable {
            struct ReleaseItem: Decodable {
                let id: String
                let title: String
                let score: Int?
            }
            let releases: [ReleaseItem]?
        }

        let decoded = try JSONDecoder().decode(MBReleaseSearchResponse.self, from: data)
        return (decoded.releases ?? [])
            .filter { ($0.score ?? 100) >= 75 }
            .map(\.id)
    }

    private func searchITunes(
        title: String,
        artist: String,
        album: String?
    ) async -> [MusicBrainzLookupCandidate] {
        var query = "\(artist) \(title)".trimmingCharacters(in: .whitespacesAndNewlines)
        if let album, !album.isEmpty && album != "Unknown Album" {
            query += " \(Self.sanitizeQueryTerm(album))"
        }
        guard !query.isEmpty else { return [] }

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
                let highResArt = item.artworkUrl100?
                    .replacingOccurrences(of: "100x100bb.jpg", with: "1400x1400bb.jpg")
                    .replacingOccurrences(of: "100x100", with: "1400x1400")
                let year = item.releaseDate.flatMap { Int($0.prefix(4)) }
                list.append(MusicBrainzLookupCandidate(
                    id: "itunes-\(item.trackId ?? UUID().hashValue)",
                    recordingId: nil,
                    title: trackName,
                    artist: artistName,
                    album: item.collectionName ?? "Unknown Album",
                    year: year,
                    directArtworkURL: highResArt
                ))
            }
            return list
        } catch {
            return []
        }
    }

    private func searchMusicBrainz(
        title: String,
        artist: String
    ) async throws -> [MusicBrainzLookupCandidate] {
        await throttleOneRequestPerSecond()

        var queryParts: [String] = []
        if !title.isEmpty { queryParts.append("recording:\"\(title)\"") }
        if !artist.isEmpty && artist != "Unknown Artist" {
            queryParts.append("artist:\"\(artist)\"")
        }
        guard !queryParts.isEmpty else { return [] }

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
                let artistCredit: [ArtistCredit]?
                let releases: [Release]?

                enum CodingKeys: String, CodingKey {
                    case id, title, releases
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
            }
            let recordings: [Recording]?
        }

        let decoded = try JSONDecoder().decode(MBRecordingSearchResponse.self, from: data)
        var candidates: [MusicBrainzLookupCandidate] = []
        var seenReleaseIds = Set<String>()

        for rec in decoded.recordings ?? [] {
            let artistName = rec.artistCredit?.first?.name ?? artist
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
                    directArtworkURL: nil
                ))
            }
        }

        return candidates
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
