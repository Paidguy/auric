import Foundation

enum SmartPlaylistSortField: String, Codable, CaseIterable, Identifiable, Sendable {
    case dateAddedDesc = "Recently Added"
    case playCountDesc = "Most Played"
    case sampleRateDesc = "Highest Sample Rate"
    case titleAsc = "Title (A–Z)"
    case yearDesc = "Newest Release Year"

    var id: String { rawValue }
}

struct SmartPlaylistRules: Codable, Equatable, Sendable {
    var losslessOnly: Bool = false
    var hiResOnly: Bool = false
    var favoritesOnly: Bool = false
    var genreContains: String = ""
    var artistContains: String = ""
    var minimumSampleRateHz: Int = 0
    var minYear: Int?
    var maxYear: Int?
    var minimumPlayCount: Int = 0
    var maxTracksLimit: Int = 50
    var sortField: SmartPlaylistSortField = .dateAddedDesc

    func encodeToJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decode(from json: String?) -> SmartPlaylistRules? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(SmartPlaylistRules.self, from: data)
    }

    var summaryDescription: String {
        var badges: [String] = []
        if hiResOnly { badges.append("Hi-Res Only") }
        else if losslessOnly { badges.append("Lossless Only") }
        if favoritesOnly { badges.append("Favorites") }
        if !genreContains.isEmpty { badges.append("Genre: \(genreContains)") }
        if !artistContains.isEmpty { badges.append("Artist: \(artistContains)") }
        if minimumSampleRateHz > 0 {
            badges.append("≥ \(Formatters.formatSampleRate(minimumSampleRateHz))")
        }
        if let minY = minYear {
            badges.append("From \(minY)")
        }
        if badges.isEmpty {
            badges.append("All Supported Tracks")
        }
        badges.append("Limit \(maxTracksLimit)")
        return badges.joined(separator: " • ")
    }
}

enum SmartPlaylistEvaluator {
    static func evaluate(rules: SmartPlaylistRules, against allTracks: [EffectiveTrack]) -> [EffectiveTrack] {
        let genreFilter = rules.genreContains.trimmingCharacters(in: .whitespacesAndNewlines)
        let artistFilter = rules.artistContains.trimmingCharacters(in: .whitespacesAndNewlines)

        let matched = allTracks.filter { track in
            guard track.isSupported else { return false }
            if rules.hiResOnly && !track.isHiRes { return false }
            if rules.losslessOnly && !track.isLossless { return false }
            if rules.favoritesOnly && !track.isFavorite { return false }
            if rules.minimumSampleRateHz > 0 && track.sampleRate < rules.minimumSampleRateHz { return false }
            if rules.minimumPlayCount > 0 && track.raw.playCount < rules.minimumPlayCount { return false }
            if let minY = rules.minYear, (track.year ?? 0) < minY { return false }
            if let maxY = rules.maxYear, (track.year ?? 9999) > maxY { return false }
            if !genreFilter.isEmpty {
                guard let g = track.genre, g.localizedCaseInsensitiveContains(genreFilter) else { return false }
            }
            if !artistFilter.isEmpty {
                let matchesArtist = track.artist.localizedCaseInsensitiveContains(artistFilter) ||
                    track.albumArtist.localizedCaseInsensitiveContains(artistFilter)
                if !matchesArtist { return false }
            }
            return true
        }

        let sorted: [EffectiveTrack]
        switch rules.sortField {
        case .dateAddedDesc:
            sorted = matched.sorted { $0.raw.dateAdded > $1.raw.dateAdded }
        case .playCountDesc:
            sorted = matched.sorted { $0.raw.playCount > $1.raw.playCount }
        case .sampleRateDesc:
            sorted = matched.sorted { $0.sampleRate > $1.sampleRate }
        case .titleAsc:
            sorted = matched.sorted { $0.raw.sortTitle.localizedCaseInsensitiveCompare($1.raw.sortTitle) == .orderedAscending }
        case .yearDesc:
            sorted = matched.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        }

        let limit = max(1, min(500, rules.maxTracksLimit))
        return Array(sorted.prefix(limit))
    }
}
