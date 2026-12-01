import Foundation
import GRDB

// MARK: - Library Folder Record

struct LibraryFolderRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "library_folders"

    var id: Int64?
    var displayName: String
    var relativePathHint: String
    var bookmarkData: Data?
    var isBuiltInDocuments: Bool
    var lastScanDate: Date?
    var isAvailable: Bool

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - Artist Record

struct ArtistRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "artists"

    var id: Int64?
    var name: String
    var sortName: String
    var musicBrainzArtistId: String?
    var albumCount: Int
    var trackCount: Int
    var representativeArtworkKey: String?

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - Album Record

struct AlbumRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "albums"

    var id: Int64?
    var title: String
    var sortTitle: String
    var albumArtist: String
    var sortAlbumArtist: String
    var artistId: Int64?
    var year: Int?
    var genre: String?
    var isCompilation: Bool
    var discCount: Int
    var trackCount: Int
    var totalDuration: Double
    var isHiRes: Bool
    var isLossless: Bool
    var artworkKey: String?
    var folderPath: String?
    var dateAdded: Date
    var musicBrainzAlbumId: String?

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - Track Record

struct TrackRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "tracks"

    var id: Int64?
    var folderId: Int64?
    var relativePath: String
    var absolutePathBookmarkHint: String
    var fileName: String
    var fileSize: Int64
    var modifiedAt: TimeInterval

    var title: String
    var sortTitle: String
    var artist: String
    var sortArtist: String
    var albumArtist: String
    var sortAlbumArtist: String
    var album: String
    var sortAlbum: String
    var albumId: Int64?
    var artistId: Int64?

    var trackNumber: Int?
    var trackTotal: Int?
    var discNumber: Int?
    var discTotal: Int?
    var year: Int?
    var genre: String?
    var composer: String?
    var comment: String?
    var isCompilation: Bool

    var replayGainTrackDb: Double?
    var replayGainAlbumDb: Double?
    var musicBrainzTrackId: String?
    var musicBrainzAlbumId: String?
    var musicBrainzArtistId: String?

    var duration: Double
    var codec: String
    var bitDepth: Int?
    var sampleRate: Int
    var channels: Int
    var bitrateKbps: Int?
    var isLossless: Bool
    var isHiRes: Bool
    var isSupported: Bool
    var unsupportedReason: String?

    var artworkKey: String?
    var embeddedLyrics: String?
    var dateAdded: Date
    var lastPlayedAt: Date?
    var playCount: Int
    var contentHash: String? = nil
    var isAvailable: Bool = true
    var bookmarkData: Data? = nil

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    var qualityBadge: String {
        if !isSupported {
            return unsupportedReason ?? "Unsupported Format"
        }
        return Formatters.qualityBadgeText(
            codec: codec,
            bitDepth: bitDepth,
            sampleRate: sampleRate,
            isLossless: isLossless
        )
    }
}

// MARK: - Metadata Override Record

struct MetadataOverrideRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "overrides"

    var trackId: Int64
    var title: String?
    var artist: String?
    var albumArtist: String?
    var album: String?
    var trackNumber: Int?
    var discNumber: Int?
    var year: Int?
    var genre: String?
    var composer: String?
    var comment: String?
    var customArtworkKey: String?
    var updatedAt: Date = Date()

    var id: Int64 { trackId }
}

// MARK: - Favorite Record

struct FavoriteRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "favorites"

    var trackId: Int64
    var createdAt: Date

    var id: Int64 { trackId }
}

// MARK: - Playlist & PlaylistItem Records

struct PlaylistRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "playlists"

    var id: Int64?
    var name: String
    var details: String?
    var isSmart: Bool
    var smartRulesJSON: String?
    var customArtworkKey: String?
    var sortOrder: Int = 0
    var createdAt: Date
    var updatedAt: Date

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct PlaylistItemRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "playlist_items"

    var id: Int64?
    var playlistId: Int64
    var trackId: Int64
    var position: Int
    var addedAt: Date

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - Play History Record

struct PlayHistoryRecord: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "play_history"

    var id: Int64?
    var trackId: Int64
    var playedAt: Date
    var listenedSeconds: Double
    var wasBitPerfect: Bool

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - Lyrics Cache Record

struct LyricsCacheRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "lyrics_cache"

    var trackId: Int64
    var source: String
    var format: String
    var rawContent: String
    var updatedAt: Date

    var id: Int64 { trackId }
}

// MARK: - Animated Artwork Cache Record

struct AnimatedArtworkCacheRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "animated_artwork_cache"

    var lookupKey: String
    var artist: String
    var album: String
    var squareHLSURL: String?
    var tallHLSURL: String?
    var isNegativeCache: Bool
    var updatedAt: Date

    var id: String { lookupKey }
}

// MARK: - Artist Profile & Portrait Cache Record

struct ArtistProfileRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "artist_profiles"

    var normalizedName: String
    var displayName: String
    var biography: String?
    var genre: String?
    var country: String?
    var formedYear: Int?
    var portraitArtworkKey: String?
    var bannerArtworkKey: String?
    var musicBrainzArtistId: String?
    var isNegativeCache: Bool
    var updatedAt: Date

    var id: String { normalizedName }
}

// MARK: - Effective Track (Merged with Overrides & Favorite state)

struct EffectiveTrack: Identifiable, Hashable, Sendable {
    let raw: TrackRecord
    let overrideRecord: MetadataOverrideRecord?
    var isFavorite: Bool

    var id: Int64 { raw.id ?? 0 }

    var title: String { overrideRecord?.title ?? raw.title }
    var artist: String { overrideRecord?.artist ?? raw.artist }
    var albumArtist: String { overrideRecord?.albumArtist ?? raw.albumArtist }
    var album: String { overrideRecord?.album ?? raw.album }
    var trackNumber: Int? { overrideRecord?.trackNumber ?? raw.trackNumber }
    var discNumber: Int? { overrideRecord?.discNumber ?? raw.discNumber }
    var year: Int? { overrideRecord?.year ?? raw.year }
    var genre: String? { overrideRecord?.genre ?? raw.genre }
    var composer: String? { overrideRecord?.composer ?? raw.composer }
    var comment: String? { overrideRecord?.comment ?? raw.comment }
    var artworkKey: String? { overrideRecord?.customArtworkKey ?? raw.artworkKey }

    var duration: Double { raw.duration }
    var codec: String { raw.codec }
    var bitDepth: Int? { raw.bitDepth }
    var sampleRate: Int { raw.sampleRate }
    var channels: Int { raw.channels }
    var bitrateKbps: Int? { raw.bitrateKbps }
    var isLossless: Bool { raw.isLossless }
    var isHiRes: Bool { raw.isHiRes }
    var isSupported: Bool { raw.isSupported }
    var unsupportedReason: String? { raw.unsupportedReason }
    var qualityBadge: String { raw.qualityBadge }
    var replayGainTrackDb: Double? { raw.replayGainTrackDb }
    var replayGainAlbumDb: Double? { raw.replayGainAlbumDb }
    var isAvailable: Bool { raw.isAvailable }
    var contentHash: String? { raw.contentHash }
}
