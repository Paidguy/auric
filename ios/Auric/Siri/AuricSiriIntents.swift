import AppIntents
import CoreSpotlight
import Foundation
import MediaPlayer
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Siri & App Intents Domain Enums

enum AuricShuffleStateAppEnum: String, AppEnum, Sendable {
    case on
    case off
    case toggle

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Shuffle State")
    }

    static var caseDisplayRepresentations: [AuricShuffleStateAppEnum: DisplayRepresentation] {
        [
            .on: DisplayRepresentation(title: "On", subtitle: "Enable true Fisher–Yates random shuffle"),
            .off: DisplayRepresentation(title: "Off", subtitle: "Play tracks in canonical order"),
            .toggle: DisplayRepresentation(title: "Toggle", subtitle: "Switch between shuffled and normal order")
        ]
    }
}

enum AuricRepeatModeAppEnum: String, AppEnum, Sendable {
    case off
    case all
    case one

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Repeat Mode")
    }

    static var caseDisplayRepresentations: [AuricRepeatModeAppEnum: DisplayRepresentation] {
        [
            .off: DisplayRepresentation(title: "Off", subtitle: "Do not repeat queue"),
            .all: DisplayRepresentation(title: "Repeat All", subtitle: "Loop the entire playback queue"),
            .one: DisplayRepresentation(title: "Repeat One", subtitle: "Loop the current song")
        ]
    }

    var engineMode: RepeatMode {
        switch self {
        case .off: return .off
        case .all: return .all
        case .one: return .one
        }
    }
}

enum AuricQueuePlacementAppEnum: String, AppEnum, Sendable {
    case playNext
    case addToQueue

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Queue Position")
    }

    static var caseDisplayRepresentations: [AuricQueuePlacementAppEnum: DisplayRepresentation] {
        [
            .playNext: DisplayRepresentation(title: "Play Next", subtitle: "Insert immediately after the current track"),
            .addToQueue: DisplayRepresentation(title: "Add to Queue", subtitle: "Append to the end of the playback queue")
        ]
    }
}

enum AuricFavoriteActionAppEnum: String, AppEnum, Sendable {
    case favorite
    case unfavorite
    case toggle

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Favorite Action")
    }

    static var caseDisplayRepresentations: [AuricFavoriteActionAppEnum: DisplayRepresentation] {
        [
            .favorite: DisplayRepresentation(title: "Add to Favorites"),
            .unfavorite: DisplayRepresentation(title: "Remove from Favorites"),
            .toggle: DisplayRepresentation(title: "Toggle Favorite")
        ]
    }
}

// MARK: - 1. Discoverable Song Entity (AppEntity + IndexedEntity)

struct AuricSongEntity: AppEntity, IndexedEntity, Identifiable, Hashable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(
            name: LocalizedStringResource("Song"),
            numericFormat: LocalizedStringResource("\(placeholder: .int) songs")
        )
    }

    static var defaultQuery = AuricSongEntityQuery()

    var id: String

    @Property(title: "Title")
    var title: String

    @Property(title: "Artist")
    var artist: String

    @Property(title: "Album")
    var album: String

    @Property(title: "Genre")
    var genre: String

    @Property(title: "Duration")
    var durationSeconds: Double

    @Property(title: "Favorite")
    var isFavorite: Bool

    @Property(title: "Audio Quality")
    var qualityBadge: String

    var trackId: Int64?
    var artworkKey: String?
    var isAvailable: Bool
    var isSupported: Bool

    init(
        id: String,
        trackId: Int64?,
        title: String,
        artist: String,
        album: String,
        genre: String,
        durationSeconds: Double,
        isFavorite: Bool,
        qualityBadge: String,
        artworkKey: String?,
        isAvailable: Bool,
        isSupported: Bool
    ) {
        self.id = id
        self.trackId = trackId
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.durationSeconds = durationSeconds
        self.isFavorite = isFavorite
        self.qualityBadge = qualityBadge
        self.artworkKey = artworkKey
        self.isAvailable = isAvailable
        self.isSupported = isSupported
    }

    init(track: EffectiveTrack) {
        let numericId = track.id
        self.init(
            id: "track:\(numericId)",
            trackId: numericId,
            title: track.title,
            artist: track.artist,
            album: track.album,
            genre: track.genre ?? "",
            durationSeconds: track.duration,
            isFavorite: track.isFavorite,
            qualityBadge: track.raw.qualityBadge,
            artworkKey: track.artworkKey,
            isAvailable: track.isAvailable,
            isSupported: track.isSupported
        )
    }

    var displayRepresentation: DisplayRepresentation {
        let subtitle = album.isEmpty ? artist : "\(artist) · \(album)"
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            return DisplayRepresentation(
                title: "\(title)",
                subtitle: "\(subtitle)",
                image: .init(url: thumbURL)
            )
        }
        return DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)",
            image: .init(systemName: isFavorite ? "star.fill" : "music.note")
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attrs = CSSearchableItemAttributeSet(contentType: UTType.audio)
        attrs.title = title
        attrs.artist = artist
        attrs.album = album
        attrs.musicalGenre = genre.isEmpty ? nil : genre
        attrs.duration = NSNumber(value: durationSeconds)
        attrs.contentDescription = "\(artist) · \(album) (\(qualityBadge))"
        attrs.keywords = [title, artist, album, genre, "Auric", isFavorite ? "Favorite" : ""].filter { !$0.isEmpty }
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            attrs.thumbnailURL = thumbURL
        }
        return attrs
    }

    static func == (lhs: AuricSongEntity, rhs: AuricSongEntity) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct AuricSongEntityQuery: EntityStringQuery, EnumerableEntityQuery {
    func entities(for identifiers: [AuricSongEntity.ID]) async throws -> [AuricSongEntity] {
        let all = await MainActor.run { AppState.shared.siriAllTracks() }
        let idSet = Set(identifiers)
        return all
            .map { AuricSongEntity(track: $0) }
            .filter { idSet.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AuricSongEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = await MainActor.run { AppState.shared.siriAllTracks() }
        guard !query.isEmpty else {
            return Array(all.prefix(25).map { AuricSongEntity(track: $0) })
        }
        let matches = AuricSiriLibraryResolver.rankTracks(query: query, in: all)
        return Array(matches.prefix(25).map { AuricSongEntity(track: $0) })
    }

    func suggestedEntities() async throws -> [AuricSongEntity] {
        let all = await MainActor.run { AppState.shared.siriSuggestedTracks() }
        return Array(all.prefix(20).map { AuricSongEntity(track: $0) })
    }

    func allEntities() async throws -> [AuricSongEntity] {
        let all = await MainActor.run { AppState.shared.siriAllTracks() }
        return Array(all.prefix(250).map { AuricSongEntity(track: $0) })
    }
}

// MARK: - 2. Discoverable Album Entity (AppEntity + IndexedEntity)

struct AuricAlbumEntity: AppEntity, IndexedEntity, Identifiable, Hashable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(
            name: LocalizedStringResource("Album"),
            numericFormat: LocalizedStringResource("\(placeholder: .int) albums")
        )
    }

    static var defaultQuery = AuricAlbumEntityQuery()

    var id: String

    @Property(title: "Title")
    var title: String

    @Property(title: "Artist")
    var artist: String

    @Property(title: "Track Count")
    var trackCount: Int

    @Property(title: "Release Year")
    var releaseYear: Int?

    var albumId: Int64?
    var artworkKey: String?

    init(
        id: String,
        albumId: Int64?,
        title: String,
        artist: String,
        trackCount: Int,
        releaseYear: Int?,
        artworkKey: String?
    ) {
        self.id = id
        self.albumId = albumId
        self.title = title
        self.artist = artist
        self.trackCount = trackCount
        self.releaseYear = releaseYear
        self.artworkKey = artworkKey
    }

    init(album: AlbumRecord) {
        let rawId = album.id ?? Int64(abs(album.title.hashValue))
        self.init(
            id: "album:\(rawId)",
            albumId: album.id,
            title: album.title,
            artist: album.albumArtist,
            trackCount: album.trackCount,
            releaseYear: album.year,
            artworkKey: album.artworkKey
        )
    }

    var displayRepresentation: DisplayRepresentation {
        let countText = "\(trackCount) \(trackCount == 1 ? "song" : "songs")"
        let subtitle = releaseYear.map { "\(artist) · \($0) · \(countText)" } ?? "\(artist) · \(countText)"
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            return DisplayRepresentation(
                title: "\(title)",
                subtitle: "\(subtitle)",
                image: .init(url: thumbURL)
            )
        }
        return DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)",
            image: .init(systemName: "square.stack.fill")
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attrs = CSSearchableItemAttributeSet(contentType: UTType.audio)
        attrs.title = title
        attrs.artist = artist
        attrs.album = title
        attrs.contentDescription = "\(artist) · \(trackCount) songs"
        attrs.keywords = [title, artist, "Album", "Auric"].filter { !$0.isEmpty }
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            attrs.thumbnailURL = thumbURL
        }
        return attrs
    }

    static func == (lhs: AuricAlbumEntity, rhs: AuricAlbumEntity) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct AuricAlbumEntityQuery: EntityStringQuery, EnumerableEntityQuery {
    func entities(for identifiers: [AuricAlbumEntity.ID]) async throws -> [AuricAlbumEntity] {
        let all = await MainActor.run { AppState.shared.siriAllAlbums() }
        let idSet = Set(identifiers)
        return all
            .map { AuricAlbumEntity(album: $0) }
            .filter { idSet.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AuricAlbumEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = await MainActor.run { AppState.shared.siriAllAlbums() }
        guard !query.isEmpty else {
            return Array(all.prefix(25).map { AuricAlbumEntity(album: $0) })
        }
        let matches = AuricSiriLibraryResolver.rankAlbums(query: query, in: all)
        return Array(matches.prefix(25).map { AuricAlbumEntity(album: $0) })
    }

    func suggestedEntities() async throws -> [AuricAlbumEntity] {
        let all = await MainActor.run { AppState.shared.siriAllAlbums() }
        return Array(all.prefix(20).map { AuricAlbumEntity(album: $0) })
    }

    func allEntities() async throws -> [AuricAlbumEntity] {
        let all = await MainActor.run { AppState.shared.siriAllAlbums() }
        return Array(all.prefix(200).map { AuricAlbumEntity(album: $0) })
    }
}

// MARK: - 3. Discoverable Artist Entity (AppEntity + IndexedEntity)

struct AuricArtistEntity: AppEntity, IndexedEntity, Identifiable, Hashable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(
            name: LocalizedStringResource("Artist"),
            numericFormat: LocalizedStringResource("\(placeholder: .int) artists")
        )
    }

    static var defaultQuery = AuricArtistEntityQuery()

    var id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Album Count")
    var albumCount: Int

    @Property(title: "Song Count")
    var trackCount: Int

    var artistId: Int64?
    var artworkKey: String?

    init(
        id: String,
        artistId: Int64?,
        name: String,
        albumCount: Int,
        trackCount: Int,
        artworkKey: String?
    ) {
        self.id = id
        self.artistId = artistId
        self.name = name
        self.albumCount = albumCount
        self.trackCount = trackCount
        self.artworkKey = artworkKey
    }

    init(artist: ArtistRecord, portraitArtworkKey: String? = nil) {
        let rawId = artist.id ?? Int64(abs(artist.name.hashValue))
        self.init(
            id: "artist:\(rawId)",
            artistId: artist.id,
            name: artist.name,
            albumCount: artist.albumCount,
            trackCount: artist.trackCount,
            artworkKey: portraitArtworkKey ?? artist.representativeArtworkKey
        )
    }

    var displayRepresentation: DisplayRepresentation {
        let subtitle = "\(albumCount) \(albumCount == 1 ? "album" : "albums") · \(trackCount) \(trackCount == 1 ? "song" : "songs")"
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            return DisplayRepresentation(
                title: "\(name)",
                subtitle: "\(subtitle)",
                image: .init(url: thumbURL)
            )
        }
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(subtitle)",
            image: .init(systemName: "music.mic")
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attrs = CSSearchableItemAttributeSet(contentType: UTType.audio)
        attrs.title = name
        attrs.artist = name
        attrs.contentDescription = "\(albumCount) albums · \(trackCount) songs in Auric"
        attrs.keywords = [name, "Artist", "Auric"].filter { !$0.isEmpty }
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            attrs.thumbnailURL = thumbURL
        }
        return attrs
    }

    static func == (lhs: AuricArtistEntity, rhs: AuricArtistEntity) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct AuricArtistEntityQuery: EntityStringQuery, EnumerableEntityQuery {
    func entities(for identifiers: [AuricArtistEntity.ID]) async throws -> [AuricArtistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllArtistEntities() }
        let idSet = Set(identifiers)
        return all.filter { idSet.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AuricArtistEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = await MainActor.run { AppState.shared.siriAllArtistEntities() }
        guard !query.isEmpty else {
            return Array(all.prefix(25))
        }
        let matches = AuricSiriLibraryResolver.rankArtistEntities(query: query, in: all)
        return Array(matches.prefix(25))
    }

    func suggestedEntities() async throws -> [AuricArtistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllArtistEntities() }
        return Array(all.prefix(20))
    }

    func allEntities() async throws -> [AuricArtistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllArtistEntities() }
        return Array(all.prefix(200))
    }
}

// MARK: - 4. Discoverable Playlist Entity (AppEntity + IndexedEntity)

struct AuricPlaylistEntity: AppEntity, IndexedEntity, Identifiable, Hashable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(
            name: LocalizedStringResource("Playlist"),
            numericFormat: LocalizedStringResource("\(placeholder: .int) playlists")
        )
    }

    static var defaultQuery = AuricPlaylistEntityQuery()

    var id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Song Count")
    var trackCount: Int

    @Property(title: "Smart Playlist")
    var isSmart: Bool

    var playlistId: Int64
    var artworkKey: String?

    init(
        id: String,
        playlistId: Int64,
        name: String,
        trackCount: Int,
        isSmart: Bool,
        artworkKey: String?
    ) {
        self.id = id
        self.playlistId = playlistId
        self.name = name
        self.trackCount = trackCount
        self.isSmart = isSmart
        self.artworkKey = artworkKey
    }

    init(playlistWithTracks: PlaylistWithTracks) {
        self.init(
            id: "playlist:\(playlistWithTracks.id)",
            playlistId: playlistWithTracks.id,
            name: playlistWithTracks.playlist.name,
            trackCount: playlistWithTracks.tracks.count,
            isSmart: playlistWithTracks.playlist.isSmart,
            artworkKey: playlistWithTracks.artworkKeys.first
        )
    }

    var displayRepresentation: DisplayRepresentation {
        let typeLabel = isSmart ? "Smart Playlist" : "Playlist"
        let subtitle = "\(typeLabel) · \(trackCount) \(trackCount == 1 ? "song" : "songs")"
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            return DisplayRepresentation(
                title: "\(name)",
                subtitle: "\(subtitle)",
                image: .init(url: thumbURL)
            )
        }
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(subtitle)",
            image: .init(systemName: isSmart ? "sparkles" : "music.note.list")
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attrs = CSSearchableItemAttributeSet(contentType: UTType.audio)
        attrs.title = name
        attrs.contentDescription = "\(trackCount) songs · Auric Playlist"
        attrs.keywords = [name, "Playlist", "Auric"].filter { !$0.isEmpty }
        if let thumbURL = ArtworkCache.shared.cachedThumbnailFileURL(forKey: artworkKey) {
            attrs.thumbnailURL = thumbURL
        }
        return attrs
    }

    static func == (lhs: AuricPlaylistEntity, rhs: AuricPlaylistEntity) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct AuricPlaylistEntityQuery: EntityStringQuery, EnumerableEntityQuery {
    func entities(for identifiers: [AuricPlaylistEntity.ID]) async throws -> [AuricPlaylistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllPlaylists() }
        let idSet = Set(identifiers)
        return all
            .map { AuricPlaylistEntity(playlistWithTracks: $0) }
            .filter { idSet.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AuricPlaylistEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = await MainActor.run { AppState.shared.siriAllPlaylists() }
        guard !query.isEmpty else {
            return all.map { AuricPlaylistEntity(playlistWithTracks: $0) }
        }
        let matches = AuricSiriLibraryResolver.rankPlaylists(query: query, in: all)
        return matches.map { AuricPlaylistEntity(playlistWithTracks: $0) }
    }

    func suggestedEntities() async throws -> [AuricPlaylistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllPlaylists() }
        return Array(all.prefix(20).map { AuricPlaylistEntity(playlistWithTracks: $0) })
    }

    func allEntities() async throws -> [AuricPlaylistEntity] {
        let all = await MainActor.run { AppState.shared.siriAllPlaylists() }
        return all.map { AuricPlaylistEntity(playlistWithTracks: $0) }
    }
}

// MARK: - 5. Intelligent Local Library Matching & Spotlight Indexer

enum AuricSiriLibraryResolver {
    static func normalize(_ raw: String) -> String {
        let lowered = raw.lowercased()
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let allowed = CharacterSet.alphanumerics.union(.whitespaces)
        let scalars = lowered.unicodeScalars.map { allowed.contains($0) ? Character($0) : Character(" ") }
        return String(scalars)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func scoreMatch(candidate: String, query: String) -> Int {
        let normCandidate = normalize(candidate)
        let normQuery = normalize(query)
        guard !normCandidate.isEmpty, !normQuery.isEmpty else { return 0 }
        if normCandidate == normQuery { return 1000 }
        if normCandidate.hasPrefix(normQuery) { return 820 }
        if normCandidate.contains(normQuery) { return 650 }

        let queryTokens = normQuery.split(separator: " ").map(String.init)
        guard !queryTokens.isEmpty else { return 0 }
        var matchedTokens = 0
        for token in queryTokens where normCandidate.contains(token) {
            matchedTokens += 1
        }
        if matchedTokens == queryTokens.count {
            return 520
        }
        if matchedTokens > 0 {
            return (matchedTokens * 300) / queryTokens.count
        }
        return 0
    }

    static func rankTracks(query: String, in tracks: [EffectiveTrack]) -> [EffectiveTrack] {
        let scored: [(track: EffectiveTrack, score: Int)] = tracks.compactMap { track in
            let titleScore = scoreMatch(candidate: track.title, query: query)
            let artistScore = scoreMatch(candidate: track.artist, query: query)
            let combinedScore = scoreMatch(candidate: "\(track.title) \(track.artist)", query: query)
            let albumScore = scoreMatch(candidate: track.album, query: query)
            let best = max(titleScore, combinedScore, (artistScore * 3) / 4, (albumScore * 2) / 3)
            guard best > 0 else { return nil }
            let availabilityBonus = (track.isSupported && track.isAvailable) ? 25 : 0
            return (track, best + availabilityBonus)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                if lhs.track.raw.playCount != rhs.track.raw.playCount {
                    return lhs.track.raw.playCount > rhs.track.raw.playCount
                }
                return lhs.track.title.localizedCaseInsensitiveCompare(rhs.track.title) == .orderedAscending
            }
            .map(\.track)
    }

    static func rankAlbums(query: String, in albums: [AlbumRecord]) -> [AlbumRecord] {
        let scored: [(album: AlbumRecord, score: Int)] = albums.compactMap { album in
            let titleScore = scoreMatch(candidate: album.title, query: query)
            let combinedScore = scoreMatch(candidate: "\(album.title) \(album.albumArtist)", query: query)
            let artistScore = scoreMatch(candidate: album.albumArtist, query: query)
            let best = max(titleScore, combinedScore, (artistScore * 3) / 4)
            guard best > 0 else { return nil }
            return (album, best)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.album.title.localizedCaseInsensitiveCompare(rhs.album.title) == .orderedAscending
            }
            .map(\.album)
    }

    static func rankArtistEntities(query: String, in artists: [AuricArtistEntity]) -> [AuricArtistEntity] {
        let scored: [(artist: AuricArtistEntity, score: Int)] = artists.compactMap { artist in
            let s = scoreMatch(candidate: artist.name, query: query)
            guard s > 0 else { return nil }
            return (artist, s)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.artist.trackCount > rhs.artist.trackCount
            }
            .map(\.artist)
    }

    static func rankPlaylists(query: String, in playlists: [PlaylistWithTracks]) -> [PlaylistWithTracks] {
        let cleaned = query
            .replacingOccurrences(of: "playlist", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "my ", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = cleaned.isEmpty ? query : cleaned

        let scored: [(playlist: PlaylistWithTracks, score: Int)] = playlists.compactMap { pl in
            let s = max(
                scoreMatch(candidate: pl.playlist.name, query: effectiveQuery),
                scoreMatch(candidate: pl.playlist.name, query: query)
            )
            guard s > 0 else { return nil }
            return (pl, s)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.playlist.tracks.count > rhs.playlist.tracks.count
            }
            .map(\.playlist)
    }

    static func bestMatchingTracks(query: String, in tracks: [EffectiveTrack]) -> [EffectiveTrack] {
        rankTracks(query: query, in: tracks)
    }

    static func bestMatchingAlbums(query: String, in albums: [AlbumRecord]) -> [AlbumRecord] {
        rankAlbums(query: query, in: albums)
    }

    static func bestMatchingArtists(query: String, in artists: [AuricArtistEntity]) -> [AuricArtistEntity] {
        rankArtistEntities(query: query, in: artists)
    }

    static func bestMatchingPlaylists(query: String, in playlists: [PlaylistWithTracks]) -> [PlaylistWithTracks] {
        rankPlaylists(query: query, in: playlists)
    }
}

actor AuricSpotlightIndexer {
    static let shared = AuricSpotlightIndexer()

    private let domainIdentifier = "com.paidguy.auric.library"
    private var indexingTask: Task<Void, Never>?
    private var lastIndexedSignature: Int = 0

    func scheduleLibraryIndexSync(
        tracks: [EffectiveTrack],
        albums: [AlbumRecord],
        artists: [AuricArtistEntity],
        playlists: [PlaylistWithTracks]
    ) {
        var hasher = Hasher()
        hasher.combine(tracks.count)
        hasher.combine(albums.count)
        hasher.combine(artists.count)
        hasher.combine(playlists.count)
        for t in tracks.prefix(64) {
            hasher.combine(t.id)
            hasher.combine(t.title)
            hasher.combine(t.isFavorite)
        }
        for pl in playlists {
            hasher.combine(pl.id)
            hasher.combine(pl.playlist.name)
            hasher.combine(pl.tracks.count)
        }
        let signature = hasher.finalize()
        guard signature != lastIndexedSignature else { return }
        lastIndexedSignature = signature

        indexingTask?.cancel()
        indexingTask = Task(priority: .utility) {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }

            AuricShortcutsProvider.updateAppShortcutParameters()

            guard CSSearchableIndex.isIndexingAvailable() else { return }
            let index = CSSearchableIndex.default()

            var items: [CSSearchableItem] = []
            items.reserveCapacity(min(tracks.count, 350) + albums.count + artists.count + playlists.count)

            for track in tracks.prefix(350) {
                let entity = AuricSongEntity(track: track)
                let item = CSSearchableItem(
                    uniqueIdentifier: entity.id,
                    domainIdentifier: "\(self.domainIdentifier).songs",
                    attributeSet: entity.attributeSet
                )
                items.append(item)
            }

            for album in albums.prefix(150) {
                let entity = AuricAlbumEntity(album: album)
                let item = CSSearchableItem(
                    uniqueIdentifier: entity.id,
                    domainIdentifier: "\(self.domainIdentifier).albums",
                    attributeSet: entity.attributeSet
                )
                items.append(item)
            }

            for artist in artists.prefix(150) {
                let item = CSSearchableItem(
                    uniqueIdentifier: artist.id,
                    domainIdentifier: "\(self.domainIdentifier).artists",
                    attributeSet: artist.attributeSet
                )
                items.append(item)
            }

            for pl in playlists {
                let entity = AuricPlaylistEntity(playlistWithTracks: pl)
                let item = CSSearchableItem(
                    uniqueIdentifier: entity.id,
                    domainIdentifier: "\(self.domainIdentifier).playlists",
                    attributeSet: entity.attributeSet
                )
                items.append(item)
            }

            try? await index.indexSearchableItems(items)
        }
    }
}

// MARK: - 6. Siri Audio Playback Intents (AudioPlaybackIntent)

struct AuricPlaySongIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Song in Auric"
    static var description = IntentDescription(
        "Plays a specific song from your offline Auric music library.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Song", requestValueDialog: IntentDialog("Which song would you like to play in Auric?"))
    var song: AuricSongEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$song)") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let allTracks = appState.siriAllTracks()
        guard !allTracks.isEmpty else {
            return .result(dialog: "Your Auric music library is currently empty. Add a music folder or import audio files in Auric first.")
        }

        guard let matched = appState.siriResolveTrack(for: song) else {
            return .result(dialog: "I couldn't find \"\(song.title)\" in your Auric library.")
        }

        guard matched.isSupported else {
            return .result(dialog: "\"\(matched.title)\" uses an unsupported audio format and cannot be played.")
        }

        guard matched.isAvailable, appState.bookmarkManager.resolveTrackURL(for: matched.raw) != nil else {
            return .result(dialog: "The audio file for \"\(matched.title)\" is currently unavailable on your device.")
        }

        let albumContext = allTracks.filter {
            $0.isSupported && $0.isAvailable && ($0.raw.albumId == matched.raw.albumId && matched.raw.albumId != nil)
        }
        let queueContext = albumContext.count > 1 ? albumContext : allTracks.filter { $0.isSupported && $0.isAvailable }

        appState.audioEngine.play(track: matched, inQueue: queueContext)
        if shuffle && !appState.audioEngine.isShuffleEnabled {
            appState.audioEngine.setShuffleEnabled(true)
        }

        guard appState.audioEngine.currentTrack != nil else {
            return .result(dialog: "Auric couldn't start playback for \"\(matched.title)\".")
        }

        return .result(dialog: "Playing \"\(matched.title)\" by \(matched.artist) in Auric.")
    }
}

struct AuricPlayAlbumIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Album in Auric"
    static var description = IntentDescription(
        "Plays an album from your offline Auric library, or plays the album currently open on screen.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Album")
    var album: AuricAlbumEntity?

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$album)") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let allAlbums = appState.siriAllAlbums()
        guard !allAlbums.isEmpty else {
            return .result(dialog: "Your Auric library has no albums yet.")
        }

        let resolvedAlbum: AlbumRecord
        if let requested = album, let match = appState.siriResolveAlbum(for: requested) {
            resolvedAlbum = match
        } else if let contextual = appState.siriContextualOrCurrentAlbum() {
            resolvedAlbum = contextual
        } else {
            let picked = try await $album.requestValue("Which album would you like to play in Auric?")
            guard let match = appState.siriResolveAlbum(for: picked) else {
                return .result(dialog: "I couldn't find \"\(picked.title)\" in your Auric library.")
            }
            resolvedAlbum = match
        }

        let albumTracks = appState.siriTracks(forAlbum: resolvedAlbum)
            .filter { $0.isSupported && $0.isAvailable }

        guard let firstTrack = albumTracks.first else {
            return .result(dialog: "No playable local audio files were found for the album \"\(resolvedAlbum.title)\".")
        }

        if shuffle {
            appState.audioEngine.playShuffled(tracks: albumTracks)
            return .result(dialog: "Shuffling the album \"\(resolvedAlbum.title)\" by \(resolvedAlbum.albumArtist) in Auric.")
        } else {
            appState.audioEngine.play(track: firstTrack, inQueue: albumTracks)
            return .result(dialog: "Playing the album \"\(resolvedAlbum.title)\" by \(resolvedAlbum.albumArtist) in Auric.")
        }
    }
}

struct AuricPlayArtistIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Artist in Auric"
    static var description = IntentDescription(
        "Plays songs by a specific artist from your offline Auric library, or the artist currently open on screen.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Artist")
    var artist: AuricArtistEntity?

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play songs by \(\.$artist)") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let allTracks = appState.siriAllTracks()
        guard !allTracks.isEmpty else {
            return .result(dialog: "Your Auric library is currently empty.")
        }

        let targetArtistName: String
        if let requested = artist {
            targetArtistName = requested.name
        } else if let contextualArtist = appState.siriContextualOrCurrentArtistName() {
            targetArtistName = contextualArtist
        } else {
            let picked = try await $artist.requestValue("Which artist would you like to play in Auric?")
            targetArtistName = picked.name
        }

        let artistTracks = appState.siriTracks(forArtistName: targetArtistName)
            .filter { $0.isSupported && $0.isAvailable }

        guard let firstTrack = artistTracks.first else {
            return .result(dialog: "I couldn't find any playable songs by \(targetArtistName) in your Auric library.")
        }

        if shuffle {
            appState.audioEngine.playShuffled(tracks: artistTracks)
            return .result(dialog: "Shuffling \(artistTracks.count) \(artistTracks.count == 1 ? "song" : "songs") by \(targetArtistName) in Auric.")
        } else {
            appState.audioEngine.play(track: firstTrack, inQueue: artistTracks)
            return .result(dialog: "Playing songs by \(targetArtistName) in Auric.")
        }
    }
}

struct AuricPlayPlaylistIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Playlist in Auric"
    static var description = IntentDescription(
        "Plays a manual or smart playlist from your offline Auric library, or the playlist currently open on screen.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Playlist")
    var playlist: AuricPlaylistEntity?

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play playlist \(\.$playlist)") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let allPlaylists = appState.siriAllPlaylists()
        guard !allPlaylists.isEmpty else {
            return .result(dialog: "You don't have any playlists in Auric yet.")
        }

        let resolvedPlaylist: PlaylistWithTracks
        if let requested = playlist, let match = appState.siriResolvePlaylist(for: requested) {
            resolvedPlaylist = match
        } else if let contextual = appState.siriContextualPlaylist() {
            resolvedPlaylist = contextual
        } else {
            let picked = try await $playlist.requestValue("Which playlist would you like to play in Auric?")
            guard let match = appState.siriResolvePlaylist(for: picked) else {
                return .result(dialog: "I couldn't find the playlist \"\(picked.name)\" in Auric.")
            }
            resolvedPlaylist = match
        }

        let playable = resolvedPlaylist.tracks.filter { $0.isSupported && $0.isAvailable }
        guard let firstTrack = playable.first else {
            return .result(dialog: "The playlist \"\(resolvedPlaylist.playlist.name)\" doesn't contain any playable songs.")
        }

        if shuffle {
            appState.audioEngine.playShuffled(tracks: playable)
            return .result(dialog: "Shuffling your \"\(resolvedPlaylist.playlist.name)\" playlist in Auric.")
        } else {
            appState.audioEngine.play(track: firstTrack, inQueue: playable)
            return .result(dialog: "Playing your \"\(resolvedPlaylist.playlist.name)\" playlist in Auric.")
        }
    }
}

struct AuricPlayFavoritesIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Favorite Songs in Auric"
    static var description = IntentDescription(
        "Plays or shuffles all songs marked as Favorites in your Auric library.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play my favorite songs") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let favorites = appState.favoriteTracks.filter { $0.isSupported && $0.isAvailable }
        guard let first = favorites.first else {
            return .result(dialog: "You haven't favorited any songs in Auric yet.")
        }

        if shuffle {
            appState.audioEngine.playShuffled(tracks: favorites)
            return .result(dialog: "Shuffling \(favorites.count) favorite \(favorites.count == 1 ? "song" : "songs") in Auric.")
        } else {
            appState.audioEngine.play(track: first, inQueue: favorites)
            return .result(dialog: "Playing \(favorites.count) favorite \(favorites.count == 1 ? "song" : "songs") in Auric.")
        }
    }
}

struct AuricPlayMusicQueryIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Search and Play Music in Auric"
    static var description = IntentDescription(
        "Resolves a natural voice request (song, artist, album, playlist, favorites, lossless, or current screen context) and starts playback in Auric.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(
        title: "Music Request",
        description: "A song title, artist, album, playlist name, or contextual request such as 'favorites' or 'this album'.",
        requestValueDialog: IntentDialog("What would you like to play in Auric?")
    )
    var query: String

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$query) in Auric") {
            \.$shuffle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let allTracks = appState.siriAllTracks()
        let playableTracks = allTracks.filter { $0.isSupported && $0.isAvailable }
        guard !playableTracks.isEmpty else {
            return .result(dialog: "Your Auric music library has no playable local tracks yet.")
        }

        let rawQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let norm = AuricSiriLibraryResolver.normalize(rawQuery)
        let wantsShuffle = shuffle || norm.contains("shuffle")

        // 1. Empty / general "play music" or "shuffle library"
        if norm.isEmpty || norm == "music" || norm == "all songs" || norm == "library" || norm == "my music" || norm == "shuffle" {
            if wantsShuffle {
                appState.audioEngine.playShuffled(tracks: playableTracks)
                return .result(dialog: "Shuffling \(playableTracks.count) songs in your Auric library.")
            } else if let first = playableTracks.first {
                appState.audioEngine.play(track: first, inQueue: playableTracks)
                return .result(dialog: "Playing your Auric library starting with \"\(first.title)\".")
            }
        }

        // 2. Contextual screen commands ("this album", "this artist", "this playlist", "this song")
        if norm.contains("this album") || norm == "current album" {
            if let album = appState.siriContextualOrCurrentAlbum() {
                let tracks = appState.siriTracks(forAlbum: album).filter { $0.isSupported && $0.isAvailable }
                if let first = tracks.first {
                    if wantsShuffle {
                        appState.audioEngine.playShuffled(tracks: tracks)
                        return .result(dialog: "Shuffling \"\(album.title)\" by \(album.albumArtist) in Auric.")
                    } else {
                        appState.audioEngine.play(track: first, inQueue: tracks)
                        return .result(dialog: "Playing \"\(album.title)\" by \(album.albumArtist) in Auric.")
                    }
                }
            }
            return .result(dialog: "There is no album currently open or playing in Auric.")
        }

        if norm.contains("this playlist") || norm == "current playlist" {
            if let pl = appState.siriContextualPlaylist() {
                let tracks = pl.tracks.filter { $0.isSupported && $0.isAvailable }
                if let first = tracks.first {
                    if wantsShuffle {
                        appState.audioEngine.playShuffled(tracks: tracks)
                        return .result(dialog: "Shuffling your \"\(pl.playlist.name)\" playlist in Auric.")
                    } else {
                        appState.audioEngine.play(track: first, inQueue: tracks)
                        return .result(dialog: "Playing your \"\(pl.playlist.name)\" playlist in Auric.")
                    }
                }
            }
            return .result(dialog: "There is no playlist currently open in Auric.")
        }

        if norm.contains("this artist") || norm == "current artist" {
            if let artistName = appState.siriContextualOrCurrentArtistName() {
                let tracks = appState.siriTracks(forArtistName: artistName).filter { $0.isSupported && $0.isAvailable }
                if let first = tracks.first {
                    if wantsShuffle {
                        appState.audioEngine.playShuffled(tracks: tracks)
                        return .result(dialog: "Shuffling songs by \(artistName) in Auric.")
                    } else {
                        appState.audioEngine.play(track: first, inQueue: tracks)
                        return .result(dialog: "Playing songs by \(artistName) in Auric.")
                    }
                }
            }
            return .result(dialog: "There is no artist currently open or playing in Auric.")
        }

        // 3. Favorites / Recently Added / Lossless collections
        if norm.contains("favorite") || norm.contains("favourite") || norm.contains("liked song") {
            let favs = appState.favoriteTracks.filter { $0.isSupported && $0.isAvailable }
            guard let first = favs.first else {
                return .result(dialog: "You don't have any favorite songs in Auric yet.")
            }
            if wantsShuffle {
                appState.audioEngine.playShuffled(tracks: favs)
                return .result(dialog: "Shuffling your \(favs.count) favorite songs in Auric.")
            } else {
                appState.audioEngine.play(track: first, inQueue: favs)
                return .result(dialog: "Playing your favorite songs in Auric.")
            }
        }

        if norm.contains("recently added") || norm.contains("latest song") {
            let recent = appState.recentlyAddedTracks.filter { $0.isSupported && $0.isAvailable }
            if let first = recent.first {
                if wantsShuffle {
                    appState.audioEngine.playShuffled(tracks: recent)
                    return .result(dialog: "Shuffling your recently added songs in Auric.")
                } else {
                    appState.audioEngine.play(track: first, inQueue: recent)
                    return .result(dialog: "Playing your recently added songs in Auric.")
                }
            }
        }

        if norm.contains("lossless") || norm.contains("hi res") || norm.contains("hires") {
            let lossless = playableTracks.filter { $0.isLossless }
            if let first = lossless.first {
                if wantsShuffle {
                    appState.audioEngine.playShuffled(tracks: lossless)
                    return .result(dialog: "Shuffling \(lossless.count) lossless tracks in Auric.")
                } else {
                    appState.audioEngine.play(track: first, inQueue: lossless)
                    return .result(dialog: "Playing your lossless collection in Auric.")
                }
            }
        }

        // 4. Check exact Playlist, Artist, Album, or Song matches
        let playlists = appState.siriAllPlaylists()
        if let exactPl = AuricSiriLibraryResolver.rankPlaylists(query: rawQuery, in: playlists).first,
           AuricSiriLibraryResolver.scoreMatch(candidate: exactPl.playlist.name, query: rawQuery) >= 820 || norm.contains("playlist") {
            let plTracks = exactPl.tracks.filter { $0.isSupported && $0.isAvailable }
            if let first = plTracks.first {
                if wantsShuffle {
                    appState.audioEngine.playShuffled(tracks: plTracks)
                    return .result(dialog: "Shuffling your \"\(exactPl.playlist.name)\" playlist in Auric.")
                } else {
                    appState.audioEngine.play(track: first, inQueue: plTracks)
                    return .result(dialog: "Playing your \"\(exactPl.playlist.name)\" playlist in Auric.")
                }
            }
        }

        let artistEntities = appState.siriAllArtistEntities()
        if let topArtist = AuricSiriLibraryResolver.rankArtistEntities(query: rawQuery, in: artistEntities).first,
           AuricSiriLibraryResolver.scoreMatch(candidate: topArtist.name, query: rawQuery) == 1000 {
            let artistTracks = appState.siriTracks(forArtistName: topArtist.name).filter { $0.isSupported && $0.isAvailable }
            // Only prefer artist over song if no song has the exact same title
            let exactSongMatch = playableTracks.contains { AuricSiriLibraryResolver.scoreMatch(candidate: $0.title, query: rawQuery) == 1000 }
            if !exactSongMatch, let first = artistTracks.first {
                if wantsShuffle {
                    appState.audioEngine.playShuffled(tracks: artistTracks)
                    return .result(dialog: "Shuffling songs by \(topArtist.name) in Auric.")
                } else {
                    appState.audioEngine.play(track: first, inQueue: artistTracks)
                    return .result(dialog: "Playing songs by \(topArtist.name) in Auric.")
                }
            }
        }

        let albums = appState.siriAllAlbums()
        if let topAlbum = AuricSiriLibraryResolver.rankAlbums(query: rawQuery, in: albums).first,
           (AuricSiriLibraryResolver.scoreMatch(candidate: topAlbum.title, query: rawQuery) == 1000 && norm.contains("album")) {
            let albumTracks = appState.siriTracks(forAlbum: topAlbum).filter { $0.isSupported && $0.isAvailable }
            if let first = albumTracks.first {
                if wantsShuffle {
                    appState.audioEngine.playShuffled(tracks: albumTracks)
                    return .result(dialog: "Shuffling the album \"\(topAlbum.title)\" by \(topAlbum.albumArtist) in Auric.")
                } else {
                    appState.audioEngine.play(track: first, inQueue: albumTracks)
                    return .result(dialog: "Playing the album \"\(topAlbum.title)\" by \(topAlbum.albumArtist) in Auric.")
                }
            }
        }

        // 5. Rank matching songs and disambiguate if multiple distinct songs tie
        let rankedSongs = AuricSiriLibraryResolver.rankTracks(query: rawQuery, in: playableTracks)
        if rankedSongs.isEmpty {
            return .result(dialog: "I couldn't find anything matching \"\(rawQuery)\" in your Auric library.")
        }

        var chosenTrack = rankedSongs[0]
        if rankedSongs.count > 1 {
            let topScore = AuricSiriLibraryResolver.scoreMatch(candidate: rankedSongs[0].title, query: rawQuery)
            let ambiguousTies = rankedSongs.prefix(5).filter {
                AuricSiriLibraryResolver.scoreMatch(candidate: $0.title, query: rawQuery) == topScore && topScore > 0
            }
            if ambiguousTies.count > 1 {
                let options = ambiguousTies.map { "\($0.title) — \($0.artist)" }
                let selectedLabel = try await $query.requestDisambiguation(
                    among: options,
                    dialog: IntentDialog("Multiple songs in your Auric library match \"\(rawQuery)\". Which one would you like to play?")
                )
                if let picked = ambiguousTies.first(where: { "\($0.title) — \($0.artist)" == selectedLabel }) {
                    chosenTrack = picked
                }
            }
        }

        appState.audioEngine.play(track: chosenTrack, inQueue: playableTracks)
        if wantsShuffle && !appState.audioEngine.isShuffleEnabled {
            appState.audioEngine.setShuffleEnabled(true)
        }
        return .result(dialog: "Playing \"\(chosenTrack.title)\" by \(chosenTrack.artist) in Auric.")
    }
}

struct AuricPlayContextualTrackNumberIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Track Number in Auric"
    static var description = IntentDescription(
        "Plays a specific track number from the album or playlist currently open on screen, or from your active playback queue.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(
        title: "Track Number",
        default: 1,
        requestValueDialog: IntentDialog("Which track number would you like to play?")
    )
    var trackNumber: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Play track \(\.$trackNumber)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        guard trackNumber >= 1 else {
            return .result(dialog: "Please specify a track number starting from 1.")
        }

        let contextTracks: [EffectiveTrack]
        let contextLabel: String
        if let playlist = appState.siriContextualPlaylist() {
            contextTracks = playlist.tracks.filter { $0.isSupported && $0.isAvailable }
            contextLabel = "playlist \"\(playlist.playlist.name)\""
        } else if let album = appState.siriContextualOrCurrentAlbum() {
            contextTracks = appState.siriTracks(forAlbum: album).filter { $0.isSupported && $0.isAvailable }
            contextLabel = "album \"\(album.title)\""
        } else if !appState.audioEngine.queue.isEmpty {
            contextTracks = appState.audioEngine.queue
            contextLabel = "current playback queue"
        } else {
            return .result(dialog: "Open an album or playlist in Auric first, or start a playback queue.")
        }

        let target: EffectiveTrack? = contextTracks.first(where: { $0.trackNumber == trackNumber })
            ?? (trackNumber <= contextTracks.count ? contextTracks[trackNumber - 1] : nil)

        guard let matched = target else {
            return .result(dialog: "Track \(trackNumber) is not available in the \(contextLabel), which has \(contextTracks.count) \(contextTracks.count == 1 ? "song" : "songs").")
        }

        appState.audioEngine.play(track: matched, inQueue: contextTracks)
        return .result(dialog: "Playing track \(trackNumber), \"\(matched.title)\" by \(matched.artist), from the \(contextLabel).")
    }
}

// MARK: - 7. Playback Transport, Queue, Shuffle & Repeat Intents

struct AuricResumePlaybackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Resume Music in Auric"
    static var description = IntentDescription(
        "Resumes your current playback queue in Auric, or starts playing your library if nothing is active.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let engine = appState.audioEngine

        if let current = engine.currentTrack {
            if !engine.isPlaying {
                engine.resume()
            }
            return .result(dialog: "Resuming \"\(current.title)\" by \(current.artist) in Auric.")
        }

        let playable = appState.siriAllTracks().filter { $0.isSupported && $0.isAvailable }
        guard let first = playable.first else {
            return .result(dialog: "Your Auric library is empty. Import songs or link a music folder in Auric first.")
        }

        engine.play(track: first, inQueue: playable)
        return .result(dialog: "Playing \"\(first.title)\" by \(first.artist) in Auric.")
    }
}

struct AuricPausePlaybackIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause Music in Auric"
    static var description = IntentDescription(
        "Pauses active audio playback in Auric.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = AppState.shared.audioEngine
        guard let current = engine.currentTrack else {
            return .result(dialog: "Nothing is currently playing in Auric.")
        }
        if engine.isPlaying {
            engine.pause()
            return .result(dialog: "Paused \"\(current.title)\" in Auric.")
        } else {
            return .result(dialog: "Auric is already paused on \"\(current.title)\".")
        }
    }
}

struct AuricNextTrackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Next Track in Auric"
    static var description = IntentDescription(
        "Skips to the next song in your Auric playback queue.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = AppState.shared.audioEngine
        guard !engine.queue.isEmpty else {
            return .result(dialog: "Your Auric playback queue is currently empty.")
        }
        engine.skipToNext()
        if let nowPlaying = engine.currentTrack {
            return .result(dialog: "Playing next track: \"\(nowPlaying.title)\" by \(nowPlaying.artist).")
        }
        return .result(dialog: "Skipped to the next track in Auric.")
    }
}

struct AuricPreviousTrackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Previous Track in Auric"
    static var description = IntentDescription(
        "Restarts the current track or returns to the previous track in your Auric playback queue.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = AppState.shared.audioEngine
        guard !engine.queue.isEmpty else {
            return .result(dialog: "Your Auric playback queue is currently empty.")
        }
        engine.skipToPrevious()
        if let nowPlaying = engine.currentTrack {
            return .result(dialog: "Playing \"\(nowPlaying.title)\" by \(nowPlaying.artist).")
        }
        return .result(dialog: "Returned to the previous track in Auric.")
    }
}

struct AuricSetShuffleIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Shuffle Mode in Auric"
    static var description = IntentDescription(
        "Turns true Fisher–Yates random shuffle on or off for your Auric playback queue.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Shuffle Mode", default: .on)
    var mode: AuricShuffleStateAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("Turn shuffle \(\.$mode) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let engine = appState.audioEngine

        if engine.queue.isEmpty {
            let playable = appState.siriAllTracks().filter { $0.isSupported && $0.isAvailable }
            if mode != .off, !playable.isEmpty {
                engine.playShuffled(tracks: playable)
                return .result(dialog: "Shuffle is on. Shuffling \(playable.count) songs in Auric.")
            }
            return .result(dialog: "Your Auric playback queue is currently empty.")
        }

        switch mode {
        case .on:
            engine.setShuffleEnabled(true)
        case .off:
            engine.setShuffleEnabled(false)
        case .toggle:
            engine.toggleShuffle()
        }

        let stateLabel = engine.isShuffleEnabled ? "on" : "off"
        return .result(dialog: "Shuffle is now \(stateLabel) in Auric.")
    }
}

struct AuricSetRepeatModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Repeat Mode in Auric"
    static var description = IntentDescription(
        "Sets the repeat mode in Auric to Repeat Off, Repeat All, or Repeat One.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Repeat Mode", default: .one)
    var mode: AuricRepeatModeAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("Set repeat to \(\.$mode) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = AppState.shared.audioEngine
        engine.repeatMode = mode.engineMode
        return .result(dialog: "Repeat mode set to \(engine.repeatMode.label) in Auric.")
    }
}

struct AuricQueueSongIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Queue Song in Auric"
    static var description = IntentDescription(
        "Inserts a song to play immediately next or appends it to the end of your Auric playback queue.",
        categoryName: "Playback"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Song", requestValueDialog: IntentDialog("Which song would you like to add to your Auric queue?"))
    var song: AuricSongEntity

    @Parameter(title: "Position", default: .playNext)
    var placement: AuricQueuePlacementAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$placement) \(\.$song) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        guard let matched = appState.siriResolveTrack(for: song) else {
            return .result(dialog: "I couldn't find \"\(song.title)\" in your Auric library.")
        }
        guard matched.isSupported && matched.isAvailable else {
            return .result(dialog: "\"\(matched.title)\" is currently unavailable on your device.")
        }

        switch placement {
        case .playNext:
            appState.audioEngine.playNext(matched)
            return .result(dialog: "\"\(matched.title)\" by \(matched.artist) will play next in Auric.")
        case .addToQueue:
            appState.audioEngine.addToQueue(matched)
            return .result(dialog: "Added \"\(matched.title)\" by \(matched.artist) to your Auric queue.")
        }
    }
}

// MARK: - 8. Library Management Intents (Favorites, Add to Playlist, Search & Open)

struct AuricFavoriteSongIntent: AppIntent {
    static var title: LocalizedStringResource = "Favorite Song in Auric"
    static var description = IntentDescription(
        "Adds or removes the currently playing song (or a specified song) from your Auric Favorites.",
        categoryName: "Library"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Song")
    var song: AuricSongEntity?

    @Parameter(title: "Action", default: .favorite)
    var action: AuricFavoriteActionAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$action) \(\.$song) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared

        let targetTrack: EffectiveTrack
        if let requested = song, let resolved = appState.siriResolveTrack(for: requested) {
            targetTrack = resolved
        } else if let current = appState.audioEngine.currentTrack {
            targetTrack = current
        } else {
            let picked = try await $song.requestValue("Which song would you like to favorite in Auric?")
            guard let resolved = appState.siriResolveTrack(for: picked) else {
                return .result(dialog: "I couldn't find \"\(picked.title)\" in your Auric library.")
            }
            targetTrack = resolved
        }

        let desiredFavoriteState: Bool
        switch action {
        case .favorite:
            desiredFavoriteState = true
        case .unfavorite:
            desiredFavoriteState = false
        case .toggle:
            desiredFavoriteState = !targetTrack.isFavorite
        }

        if targetTrack.isFavorite == desiredFavoriteState {
            if desiredFavoriteState {
                return .result(dialog: "\"\(targetTrack.title)\" is already in your Auric Favorites.")
            } else {
                return .result(dialog: "\"\(targetTrack.title)\" is not in your Auric Favorites.")
            }
        }

        appState.toggleFavorite(for: targetTrack)
        if desiredFavoriteState {
            return .result(dialog: "Added \"\(targetTrack.title)\" by \(targetTrack.artist) to your Favorites in Auric.")
        } else {
            return .result(dialog: "Removed \"\(targetTrack.title)\" from your Favorites in Auric.")
        }
    }
}

struct AuricAddSongToPlaylistIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Song to Playlist in Auric"
    static var description = IntentDescription(
        "Adds the currently playing song (or a specified song) to a playlist in your Auric library.",
        categoryName: "Library"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Playlist", requestValueDialog: IntentDialog("Which Auric playlist would you like to add the song to?"))
    var playlist: AuricPlaylistEntity

    @Parameter(title: "Song")
    var song: AuricSongEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$song) to \(\.$playlist) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared

        guard let targetPlaylist = appState.siriResolvePlaylist(for: playlist) else {
            return .result(dialog: "I couldn't find the playlist \"\(playlist.name)\" in Auric.")
        }
        guard !targetPlaylist.playlist.isSmart else {
            return .result(dialog: "\"\(targetPlaylist.playlist.name)\" is a rule-based Smart Playlist and updates automatically.")
        }

        let targetTrack: EffectiveTrack
        if let requested = song, let resolved = appState.siriResolveTrack(for: requested) {
            targetTrack = resolved
        } else if let current = appState.audioEngine.currentTrack {
            targetTrack = current
        } else {
            let picked = try await $song.requestValue("Which song would you like to add to \"\(targetPlaylist.playlist.name)\"?")
            guard let resolved = appState.siriResolveTrack(for: picked) else {
                return .result(dialog: "I couldn't find \"\(picked.title)\" in your Auric library.")
            }
            targetTrack = resolved
        }

        if targetPlaylist.tracks.contains(where: { $0.id == targetTrack.id }) {
            return .result(dialog: "\"\(targetTrack.title)\" is already in your \"\(targetPlaylist.playlist.name)\" playlist.")
        }

        appState.addTrack(targetTrack.id, toPlaylist: targetPlaylist.id)
        return .result(dialog: "Added \"\(targetTrack.title)\" by \(targetTrack.artist) to your \"\(targetPlaylist.playlist.name)\" playlist in Auric.")
    }
}

struct AuricSearchLibraryIntent: AppIntent {
    static var title: LocalizedStringResource = "Search Music Library in Auric"
    static var description = IntentDescription(
        "Searches your offline Auric library for songs, albums, artists, and playlists.",
        categoryName: "Library"
    )
    static var openAppWhenRun: Bool = true

    @Parameter(
        title: "Query",
        requestValueDialog: IntentDialog("What would you like to search for in your Auric library?")
    )
    var query: String

    static var parameterSummary: some ParameterSummary {
        Summary("Search for \(\.$query) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        appState.siriRequestedSearchQuery = trimmed
        appState.siriRequestedTab = .search

        let matchedTracks = AuricSiriLibraryResolver.rankTracks(query: trimmed, in: appState.siriAllTracks())
        let matchedAlbums = AuricSiriLibraryResolver.rankAlbums(query: trimmed, in: appState.siriAllAlbums())
        let matchedArtists = AuricSiriLibraryResolver.rankArtistEntities(query: trimmed, in: appState.siriAllArtistEntities())

        let totalMatches = matchedTracks.count + matchedAlbums.count + matchedArtists.count
        guard totalMatches > 0 else {
            return .result(dialog: "No songs, albums, or artists in your Auric library matched \"\(trimmed)\".")
        }

        return .result(
            dialog: "Found \(matchedTracks.count) \(matchedTracks.count == 1 ? "song" : "songs"), \(matchedAlbums.count) \(matchedAlbums.count == 1 ? "album" : "albums"), and \(matchedArtists.count) \(matchedArtists.count == 1 ? "artist" : "artists") matching \"\(trimmed)\" in Auric."
        )
    }
}

struct AuricOpenAlbumIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Album in Auric"
    static var description = IntentDescription(
        "Opens a specific album detail page in Auric.",
        categoryName: "Navigation"
    )
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Album", requestValueDialog: IntentDialog("Which album would you like to open in Auric?"))
    var album: AuricAlbumEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$album) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        guard let resolved = appState.siriResolveAlbum(for: album) else {
            return .result(dialog: "I couldn't find the album \"\(album.title)\" in your Auric library.")
        }
        appState.isNowPlayingPresented = false
        appState.siriNavigationAlbum = resolved
        return .result(dialog: "Opening \"\(resolved.title)\" by \(resolved.albumArtist) in Auric.")
    }
}

struct AuricOpenArtistIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Artist in Auric"
    static var description = IntentDescription(
        "Opens a specific artist page in Auric.",
        categoryName: "Navigation"
    )
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Artist", requestValueDialog: IntentDialog("Which artist would you like to open in Auric?"))
    var artist: AuricArtistEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$artist) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        guard let resolved = appState.siriResolveArtist(for: artist) else {
            return .result(dialog: "I couldn't find \(artist.name) in your Auric library.")
        }
        appState.isNowPlayingPresented = false
        appState.siriNavigationArtist = resolved
        return .result(dialog: "Opening \(resolved.name) in Auric.")
    }
}

struct AuricOpenPlaylistIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Playlist in Auric"
    static var description = IntentDescription(
        "Opens a specific playlist in Auric.",
        categoryName: "Navigation"
    )
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Playlist", requestValueDialog: IntentDialog("Which playlist would you like to open in Auric?"))
    var playlist: AuricPlaylistEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$playlist) in Auric")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appState = AppState.shared
        guard let resolved = appState.siriResolvePlaylist(for: playlist) else {
            return .result(dialog: "I couldn't find the playlist \"\(playlist.name)\" in your Auric library.")
        }
        appState.isNowPlayingPresented = false
        appState.siriNavigationPlaylistId = resolved.id
        return .result(dialog: "Opening your \"\(resolved.playlist.name)\" playlist in Auric.")
    }
}

// MARK: - 9. Out-of-the-Box Siri Voice Phrases (AppShortcutsProvider)
// NOTE: Every phrase strictly includes `\(.applicationName)` and interpolates at most one AppEntity or AppEnum parameter
// so Xcode's `appintentsmetadataprocessor` compiles cleanly with zero validation errors.

struct AuricShortcutsProvider: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .red }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AuricPlaySongIntent(),
            phrases: [
                "Play \(\.$song) in \(.applicationName)",
                "Listen to \(\.$song) in \(.applicationName)",
                "Start playing \(\.$song) on \(.applicationName)"
            ],
            shortTitle: "Play Song",
            systemImageName: "play.fill"
        )

        AppShortcut(
            intent: AuricPlayArtistIntent(),
            phrases: [
                "Play songs by \(\.$artist) in \(.applicationName)",
                "Play \(\.$artist) on \(.applicationName)"
            ],
            shortTitle: "Play Artist",
            systemImageName: "music.mic"
        )

        AppShortcut(
            intent: AuricPlayAlbumIntent(),
            phrases: [
                "Play the album \(\.$album) in \(.applicationName)",
                "Play this album in \(.applicationName)"
            ],
            shortTitle: "Play Album",
            systemImageName: "square.stack.fill"
        )

        AppShortcut(
            intent: AuricPlayPlaylistIntent(),
            phrases: [
                "Play my \(\.$playlist) playlist in \(.applicationName)",
                "Play playlist \(\.$playlist) in \(.applicationName)",
                "Play this playlist in \(.applicationName)"
            ],
            shortTitle: "Play Playlist",
            systemImageName: "music.note.list"
        )

        AppShortcut(
            intent: AuricPlayFavoritesIntent(),
            phrases: [
                "Play my favorite songs in \(.applicationName)",
                "Play my favorites in \(.applicationName)",
                "Play liked songs in \(.applicationName)"
            ],
            shortTitle: "Play Favorites",
            systemImageName: "star.fill"
        )

        AppShortcut(
            intent: AuricResumePlaybackIntent(),
            phrases: [
                "Resume my music in \(.applicationName)",
                "Resume playback in \(.applicationName)",
                "Continue playing in \(.applicationName)"
            ],
            shortTitle: "Resume Music",
            systemImageName: "play.circle.fill"
        )

        AppShortcut(
            intent: AuricPausePlaybackIntent(),
            phrases: [
                "Pause \(.applicationName)",
                "Pause my music in \(.applicationName)"
            ],
            shortTitle: "Pause Playback",
            systemImageName: "pause.circle.fill"
        )

        AppShortcut(
            intent: AuricNextTrackIntent(),
            phrases: [
                "Next track in \(.applicationName)",
                "Skip to next song in \(.applicationName)",
                "Skip song in \(.applicationName)"
            ],
            shortTitle: "Next Track",
            systemImageName: "forward.fill"
        )

        AppShortcut(
            intent: AuricPreviousTrackIntent(),
            phrases: [
                "Previous track in \(.applicationName)",
                "Previous song in \(.applicationName)"
            ],
            shortTitle: "Previous Track",
            systemImageName: "backward.fill"
        )

        AppShortcut(
            intent: AuricSetShuffleIntent(),
            phrases: [
                "Turn shuffle \(\.$mode) in \(.applicationName)",
                "Set shuffle to \(\.$mode) in \(.applicationName)"
            ],
            shortTitle: "Set Shuffle",
            systemImageName: "shuffle"
        )

        AppShortcut(
            intent: AuricSetRepeatModeIntent(),
            phrases: [
                "Set repeat to \(\.$mode) in \(.applicationName)",
                "Turn repeat \(\.$mode) in \(.applicationName)"
            ],
            shortTitle: "Set Repeat Mode",
            systemImageName: "repeat"
        )

        AppShortcut(
            intent: AuricFavoriteSongIntent(),
            phrases: [
                "Add this song to my favorites in \(.applicationName)",
                "Favorite this song in \(.applicationName)",
                "Love this song in \(.applicationName)"
            ],
            shortTitle: "Favorite Song",
            systemImageName: "star.circle.fill"
        )

        AppShortcut(
            intent: AuricAddSongToPlaylistIntent(),
            phrases: [
                "Add this song to \(\.$playlist) in \(.applicationName)",
                "Save this song to \(\.$playlist) in \(.applicationName)"
            ],
            shortTitle: "Add to Playlist",
            systemImageName: "text.badge.plus"
        )
    }
}

// MARK: - 10. Contextual NSUserActivity Constants for iOS 26/27 Siri Screen Awareness

enum AuricUserActivityType {
    static let viewingAlbum = "com.paidguy.auric.activity.viewingAlbum"
    static let viewingArtist = "com.paidguy.auric.activity.viewingArtist"
    static let viewingPlaylist = "com.paidguy.auric.activity.viewingPlaylist"
    static let nowPlayingTrack = "com.paidguy.auric.activity.nowPlayingTrack"
}
