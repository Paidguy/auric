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

    // MARK: - Artist Imagery & Biography Resolution (TheAudioDB + Deezer + MusicBrainz)

    /// Resolves and persists artist portrait imagery, biography, genre, country, and formed year
    /// when enabled. Prioritizes existing local artist portraits unless `forceRefresh` is requested.
    func resolveArtistProfileIfNeeded(
        artistName: String,
        existingArtworkKey: String? = nil,
        preferArtistPortraitOverAlbumCover: Bool = true,
        forceRefresh: Bool = false,
        database: AppDatabase = .shared,
        artworkCache: ArtworkCache = .shared
    ) async -> ArtistProfileRecord? {
        let cleanArtist = Self.sanitizeQueryTerm(artistName)
        let normalized = cleanArtist.lowercased()

        guard !cleanArtist.isEmpty,
              normalized != "unknown artist",
              normalized != "various artists",
              normalized != "untitled" else {
            return nil
        }

        if !forceRefresh, let cached = try? database.fetchArtistProfile(normalizedName: normalized) {
            if cached.isNegativeCache {
                if Date().timeIntervalSince(cached.updatedAt) < negativeLookupTTL {
                    return cached
                }
            } else {
                return cached
            }
        }

        var resolvedBio: String? = nil
        var resolvedGenre: String? = nil
        var resolvedCountry: String? = nil
        var resolvedFormedYear: Int? = nil
        var resolvedMBID: String? = nil
        var portraitURLString: String? = nil
        var bannerURLString: String? = nil

        // 1. Query TheAudioDB v1 public API (biography, formed year, country, strArtistThumb, strArtistFanart)
        if let audioDBInfo = await fetchTheAudioDBArtist(artistName: cleanArtist) {
            resolvedBio = audioDBInfo.biography
            resolvedGenre = audioDBInfo.genre
            resolvedCountry = audioDBInfo.country
            resolvedFormedYear = audioDBInfo.formedYear
            resolvedMBID = audioDBInfo.musicBrainzArtistId
            portraitURLString = audioDBInfo.thumbURL
            bannerURLString = audioDBInfo.bannerURL
        }

        // 2. Fallback to Deezer public Artist Search API for high-res 1000x1000 artist portrait if needed
        if portraitURLString == nil {
            if let deezerPortrait = await fetchDeezerArtistPortraitURL(artistName: cleanArtist) {
                portraitURLString = deezerPortrait
            }
        }

        // 3. Fallback to MusicBrainz Artist entity search for country/formedYear/MBID if biography/metadata still sparse
        if resolvedMBID == nil && resolvedCountry == nil {
            if let mbArtist = try? await fetchMusicBrainzArtistMetadata(artistName: cleanArtist) {
                resolvedMBID = resolvedMBID ?? mbArtist.id
                resolvedCountry = resolvedCountry ?? mbArtist.country
                resolvedFormedYear = resolvedFormedYear ?? mbArtist.formedYear
                if resolvedBio == nil, let disambiguation = mbArtist.disambiguation, !disambiguation.isEmpty {
                    resolvedBio = disambiguation
                }
            }
        }

        // Download & store portrait image in ArtworkCache
        var storedPortraitKey: String? = nil
        if let urlStr = portraitURLString, let url = URL(string: urlStr) {
            if let data = await downloadImageData(from: url),
               let key = await artworkCache.storeArtworkData(data) {
                storedPortraitKey = key
            }
        }

        var storedBannerKey: String? = nil
        if let bannerStr = bannerURLString, let url = URL(string: bannerStr) {
            if let data = await downloadImageData(from: url),
               let key = await artworkCache.storeArtworkData(data) {
                storedBannerKey = key
            }
        }

        let hasUsefulData = (storedPortraitKey != nil)
            || (resolvedBio?.isEmpty == false)
            || (resolvedCountry?.isEmpty == false)
            || (resolvedFormedYear != nil)

        let record = ArtistProfileRecord(
            normalizedName: normalized,
            displayName: artistName,
            biography: resolvedBio,
            genre: resolvedGenre,
            country: resolvedCountry,
            formedYear: resolvedFormedYear,
            portraitArtworkKey: storedPortraitKey ?? existingArtworkKey,
            bannerArtworkKey: storedBannerKey,
            musicBrainzArtistId: resolvedMBID,
            isNegativeCache: !hasUsefulData,
            updatedAt: Date()
        )

        let shouldUpdateArtistCover = preferArtistPortraitOverAlbumCover || (existingArtworkKey ?? "").isEmpty
        try? database.saveArtistProfile(record, overwriteArtistPortrait: shouldUpdateArtistCover)
        return record
    }

    private struct AudioDBArtistResult {
        var biography: String?
        var genre: String?
        var country: String?
        var formedYear: Int?
        var thumbURL: String?
        var bannerURL: String?
        var musicBrainzArtistId: String?
    }

    private func fetchTheAudioDBArtist(artistName: String) async -> AudioDBArtistResult? {
        guard var components = URLComponents(string: "https://www.theaudiodb.com/api/v1/json/2/search.php") else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "s", value: artistName)]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        struct AudioDBResponse: Decodable {
            struct ArtistItem: Decodable {
                let strArtist: String?
                let intFormedYear: String?
                let strGenre: String?
                let strBiographyEN: String?
                let strCountry: String?
                let strArtistThumb: String?
                let strArtistFanart: String?
                let strMusicBrainzID: String?
            }
            let artists: [ArtistItem]?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(AudioDBResponse.self, from: data)
            guard let match = (decoded.artists ?? []).first(where: { item in
                guard let name = item.strArtist else { return false }
                return Self.sanitizeQueryTerm(name).caseInsensitiveCompare(artistName) == .orderedSame
                    || name.localizedCaseInsensitiveContains(artistName)
            }) else {
                return nil
            }

            let yearInt = match.intFormedYear.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            let cleanBio = match.strBiographyEN?
                .replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            return AudioDBArtistResult(
                biography: (cleanBio?.isEmpty == false) ? cleanBio : nil,
                genre: (match.strGenre?.isEmpty == false) ? match.strGenre : nil,
                country: (match.strCountry?.isEmpty == false) ? match.strCountry : nil,
                formedYear: (yearInt ?? 0) > 1000 ? yearInt : nil,
                thumbURL: (match.strArtistThumb?.isEmpty == false) ? match.strArtistThumb : nil,
                bannerURL: (match.strArtistFanart?.isEmpty == false) ? match.strArtistFanart : nil,
                musicBrainzArtistId: (match.strMusicBrainzID?.isEmpty == false) ? match.strMusicBrainzID : nil
            )
        } catch {
            return nil
        }
    }

    private func fetchDeezerArtistPortraitURL(artistName: String) async -> String? {
        guard var components = URLComponents(string: "https://api.deezer.com/search/artist") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: artistName),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        struct DeezerArtistResponse: Decodable {
            struct Item: Decodable {
                let name: String?
                let picture_xl: String?
                let picture_big: String?
            }
            let data: [Item]?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(DeezerArtistResponse.self, from: data)
            let normalizedTarget = artistName.lowercased()

            for item in decoded.data ?? [] {
                guard let candidateName = item.name else { continue }
                let cleanedCandidate = Self.sanitizeQueryTerm(candidateName).lowercased()
                if cleanedCandidate == normalizedTarget || cleanedCandidate.contains(normalizedTarget) {
                    if let xl = item.picture_xl, !xl.isEmpty, !xl.contains("/images/artist//") {
                        return xl
                    }
                    if let big = item.picture_big, !big.isEmpty, !big.contains("/images/artist//") {
                        return big
                    }
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    private func fetchMusicBrainzArtistMetadata(artistName: String) async throws -> (id: String, country: String?, formedYear: Int?, disambiguation: String?)? {
        await throttleOneRequestPerSecond()

        guard var components = URLComponents(string: "https://musicbrainz.org/ws/2/artist") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: "artist:\"\(artistName)\""),
            URLQueryItem(name: "limit", value: "3"),
            URLQueryItem(name: "fmt", value: "json")
        ]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 9
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        struct MBArtistSearchResponse: Decodable {
            struct LifeSpan: Decodable {
                let begin: String?
            }
            struct ArtistNode: Decodable {
                let id: String
                let name: String
                let country: String?
                let disambiguation: String?
                let score: Int?
                let lifeSpan: LifeSpan?

                enum CodingKeys: String, CodingKey {
                    case id, name, country, disambiguation, score
                    case lifeSpan = "life-span"
                }
            }
            let artists: [ArtistNode]?
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        let decoded = try JSONDecoder().decode(MBArtistSearchResponse.self, from: data)
        guard let best = (decoded.artists ?? []).first(where: { ($0.score ?? 100) >= 85 }) else {
            return nil
        }
        let year = best.lifeSpan?.begin.flatMap { Int($0.prefix(4)) }
        return (best.id, best.country, year, best.disambiguation)
    }

    private func downloadImageData(from url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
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
            return nil
        }
    }

    func clearInMemoryCaches() {
        resolvedAlbumArtworkKeys.removeAll()
        negativeAlbumLookups.removeAll()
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
