import Foundation
import GRDB

struct ListeningStatsSummary: Sendable, Equatable {
    var totalPlays: Int = 0
    var totalMinutesListened: Int = 0
    var bitPerfectPercentage: Int = 100
    var topArtist: String?
    var topAlbum: String?
    var hiResTrackCount: Int = 0
    var losslessTrackCount: Int = 0
}

struct PlaylistWithTracks: Identifiable, Hashable, Sendable {
    var playlist: PlaylistRecord
    var tracks: [EffectiveTrack]
    var addedAtByTrackId: [Int64: Date] = [:]

    var id: Int64 { playlist.id ?? 0 }

    var smartRules: SmartPlaylistRules? {
        guard playlist.isSmart else { return nil }
        return SmartPlaylistRules.decode(from: playlist.smartRulesJSON)
    }

    var artworkKeys: [String] {
        if let customKey = playlist.customArtworkKey, !customKey.isEmpty {
            return [customKey]
        }
        return trackMosaicArtworkKeys
    }

    var trackMosaicArtworkKeys: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for t in tracks {
            if let key = t.artworkKey, !key.isEmpty, !seen.contains(key) {
                seen.insert(key)
                result.append(key)
                if result.count == 4 { break }
            }
        }
        return result
    }

    var totalDuration: Double {
        tracks.reduce(0.0) { $0 + $1.duration }
    }

    var losslessCount: Int {
        tracks.filter(\.isLossless).count
    }

    func addedDate(for track: EffectiveTrack) -> Date {
        addedAtByTrackId[track.id] ?? track.raw.dateAdded
    }
}

struct GenreSummary: Identifiable, Hashable, Sendable {
    var name: String
    var trackCount: Int
    var albumCount: Int
    var representativeArtworkKey: String?

    var id: String { name }
}

final class AppDatabase: Sendable {
    let dbWriter: any DatabaseWriter

    static let shared: AppDatabase = {
        do {
            let fileManager = FileManager.default
            let appSupportURL = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let dbDirectory = appSupportURL.appendingPathComponent("Database", isDirectory: true)
            try fileManager.createDirectory(at: dbDirectory, withIntermediateDirectories: true)
            let dbURL = dbDirectory.appendingPathComponent("auric_library.sqlite")

            // Create a safe pre-migration backup snapshot if the database file already exists
            if fileManager.fileExists(atPath: dbURL.path) {
                let backupURL = dbDirectory.appendingPathComponent("auric_library_backup.sqlite")
                try? fileManager.removeItem(at: backupURL)
                try? fileManager.copyItem(at: dbURL, to: backupURL)
            }

            var config = Configuration()
            config.prepareDatabase { db in
                try db.execute(sql: "PRAGMA foreign_keys = ON")
            }

            let dbPool = try DatabasePool(path: dbURL.path, configuration: config)
            return try AppDatabase(dbPool)
        } catch {
            AppLogger.database.error("Failed to open on-disk SQLite DB, falling back to in-memory: \(error.localizedDescription, privacy: .public)")
            let queue = try! DatabaseQueue()
            return try! AppDatabase(queue)
        }
    }()

    init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }

    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial_schema") { db in
            // 1. library_folders
            try db.create(table: "library_folders", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("displayName", .text).notNull()
                t.column("relativePathHint", .text).notNull()
                t.column("bookmarkData", .blob)
                t.column("isBuiltInDocuments", .boolean).notNull().defaults(to: false)
                t.column("lastScanDate", .datetime)
                t.column("isAvailable", .boolean).notNull().defaults(to: true)
            }

            // 2. artists
            try db.create(table: "artists", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull().unique(onConflict: .replace)
                t.column("sortName", .text).notNull().indexed()
                t.column("musicBrainzArtistId", .text)
                t.column("albumCount", .integer).notNull().defaults(to: 0)
                t.column("trackCount", .integer).notNull().defaults(to: 0)
                t.column("representativeArtworkKey", .text)
            }

            // 3. albums
            try db.create(table: "albums", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("title", .text).notNull()
                t.column("sortTitle", .text).notNull().indexed()
                t.column("albumArtist", .text).notNull()
                t.column("sortAlbumArtist", .text).notNull().indexed()
                t.column("artistId", .integer).references("artists", onDelete: .setNull)
                t.column("year", .integer)
                t.column("genre", .text)
                t.column("isCompilation", .boolean).notNull().defaults(to: false)
                t.column("discCount", .integer).notNull().defaults(to: 1)
                t.column("trackCount", .integer).notNull().defaults(to: 0)
                t.column("totalDuration", .double).notNull().defaults(to: 0)
                t.column("isHiRes", .boolean).notNull().defaults(to: false)
                t.column("isLossless", .boolean).notNull().defaults(to: false)
                t.column("artworkKey", .text)
                t.column("folderPath", .text)
                t.column("dateAdded", .datetime).notNull()
                t.column("musicBrainzAlbumId", .text)
                t.uniqueKey(["albumArtist", "title"], onConflict: .replace)
            }

            // 4. tracks
            try db.create(table: "tracks", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("folderId", .integer).references("library_folders", onDelete: .cascade).indexed()
                t.column("relativePath", .text).notNull()
                t.column("absolutePathBookmarkHint", .text).notNull()
                t.column("fileName", .text).notNull()
                t.column("fileSize", .integer).notNull()
                t.column("modifiedAt", .double).notNull()

                t.column("title", .text).notNull()
                t.column("sortTitle", .text).notNull().indexed()
                t.column("artist", .text).notNull().indexed()
                t.column("sortArtist", .text).notNull()
                t.column("albumArtist", .text).notNull()
                t.column("sortAlbumArtist", .text).notNull()
                t.column("album", .text).notNull().indexed()
                t.column("sortAlbum", .text).notNull()
                t.column("albumId", .integer).references("albums", onDelete: .setNull).indexed()
                t.column("artistId", .integer).references("artists", onDelete: .setNull).indexed()

                t.column("trackNumber", .integer)
                t.column("trackTotal", .integer)
                t.column("discNumber", .integer)
                t.column("discTotal", .integer)
                t.column("year", .integer)
                t.column("genre", .text).indexed()
                t.column("composer", .text)
                t.column("comment", .text)
                t.column("isCompilation", .boolean).notNull().defaults(to: false)

                t.column("replayGainTrackDb", .double)
                t.column("replayGainAlbumDb", .double)
                t.column("musicBrainzTrackId", .text)
                t.column("musicBrainzAlbumId", .text)
                t.column("musicBrainzArtistId", .text)

                t.column("duration", .double).notNull().defaults(to: 0)
                t.column("codec", .text).notNull()
                t.column("bitDepth", .integer)
                t.column("sampleRate", .integer).notNull().defaults(to: 44100)
                t.column("channels", .integer).notNull().defaults(to: 2)
                t.column("bitrateKbps", .integer)
                t.column("isLossless", .boolean).notNull().defaults(to: false)
                t.column("isHiRes", .boolean).notNull().defaults(to: false).indexed()
                t.column("isSupported", .boolean).notNull().defaults(to: true)
                t.column("unsupportedReason", .text)

                t.column("artworkKey", .text)
                t.column("embeddedLyrics", .text)
                t.column("dateAdded", .datetime).notNull().indexed()
                t.column("lastPlayedAt", .datetime).indexed()
                t.column("playCount", .integer).notNull().defaults(to: 0)

                t.uniqueKey(["folderId", "relativePath"], onConflict: .replace)
            }

            // 5. overrides (never modifies source audio files)
            try db.create(table: "overrides", ifNotExists: true) { t in
                t.primaryKey("trackId", .integer).references("tracks", onDelete: .cascade)
                t.column("title", .text)
                t.column("artist", .text)
                t.column("albumArtist", .text)
                t.column("album", .text)
                t.column("trackNumber", .integer)
                t.column("discNumber", .integer)
                t.column("year", .integer)
                t.column("genre", .text)
                t.column("composer", .text)
                t.column("comment", .text)
                t.column("customArtworkKey", .text)
                t.column("updatedAt", .datetime).notNull()
            }

            // 6. favorites
            try db.create(table: "favorites", ifNotExists: true) { t in
                t.primaryKey("trackId", .integer).references("tracks", onDelete: .cascade)
                t.column("createdAt", .datetime).notNull()
            }

            // 7. playlists & playlist_items
            try db.create(table: "playlists", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("details", .text)
                t.column("isSmart", .boolean).notNull().defaults(to: false)
                t.column("smartRulesJSON", .text)
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }

            try db.create(table: "playlist_items", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("playlistId", .integer).notNull().references("playlists", onDelete: .cascade).indexed()
                t.column("trackId", .integer).notNull().references("tracks", onDelete: .cascade).indexed()
                t.column("position", .integer).notNull()
                t.column("addedAt", .datetime).notNull()
            }

            // 8. play_history
            try db.create(table: "play_history", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("trackId", .integer).notNull().references("tracks", onDelete: .cascade).indexed()
                t.column("playedAt", .datetime).notNull().indexed()
                t.column("listenedSeconds", .double).notNull()
                t.column("wasBitPerfect", .boolean).notNull().defaults(to: false)
            }

            // 9. lyrics_cache
            try db.create(table: "lyrics_cache", ifNotExists: true) { t in
                t.primaryKey("trackId", .integer).references("tracks", onDelete: .cascade)
                t.column("source", .text).notNull()
                t.column("format", .text).notNull()
                t.column("rawContent", .text).notNull()
                t.column("updatedAt", .datetime).notNull()
            }

            // 10. FTS5 Full-Text Search table
            try db.create(virtualTable: "tracks_fts", using: FTS5()) { t in
                t.synchronize(withTable: "tracks")
                t.tokenizer = .unicode61()
                t.column("title")
                t.column("artist")
                t.column("albumArtist")
                t.column("album")
                t.column("genre")
                t.column("composer")
            }
        }

        migrator.registerMigration("v2_playlist_custom_artwork") { db in
            let columns = try db.columns(in: "playlists").map(\.name)
            if !columns.contains("customArtworkKey") {
                try db.alter(table: "playlists") { t in
                    t.add(column: "customArtworkKey", .text)
                }
            }
        }

        migrator.registerMigration("v3_playlist_sort_order") { db in
            let columns = try db.columns(in: "playlists").map(\.name)
            if !columns.contains("sortOrder") {
                try db.alter(table: "playlists") { t in
                    t.add(column: "sortOrder", .integer).notNull().defaults(to: 0)
                }
                let ids = try Int64.fetchAll(db, sql: "SELECT id FROM playlists ORDER BY updatedAt DESC")
                for (index, pid) in ids.enumerated() {
                    try db.execute(sql: "UPDATE playlists SET sortOrder = ? WHERE id = ?", arguments: [index, pid])
                }
            }
        }

        migrator.registerMigration("v4_persistent_track_identity_and_animated_artwork") { db in
            let trackColumns = try db.columns(in: "tracks").map(\.name)
            if !trackColumns.contains("contentHash") {
                try db.alter(table: "tracks") { t in
                    t.add(column: "contentHash", .text)
                }
                try db.create(index: "idx_tracks_contentHash", on: "tracks", columns: ["contentHash"], ifNotExists: true)
            }
            if !trackColumns.contains("isAvailable") {
                try db.alter(table: "tracks") { t in
                    t.add(column: "isAvailable", .boolean).notNull().defaults(to: true)
                }
                try db.create(index: "idx_tracks_isAvailable", on: "tracks", columns: ["isAvailable"], ifNotExists: true)
            }
            if !trackColumns.contains("bookmarkData") {
                try db.alter(table: "tracks") { t in
                    t.add(column: "bookmarkData", .blob)
                }
            }

            try db.create(table: "animated_artwork_cache", ifNotExists: true) { t in
                t.primaryKey("lookupKey", .text)
                t.column("artist", .text).notNull()
                t.column("album", .text).notNull()
                t.column("squareHLSURL", .text)
                t.column("tallHLSURL", .text)
                t.column("isNegativeCache", .boolean).notNull().defaults(to: false)
                t.column("updatedAt", .datetime).notNull()
            }
        }

        migrator.registerMigration("v5_artist_profiles") { db in
            try db.create(table: "artist_profiles", ifNotExists: true) { t in
                t.primaryKey("normalizedName", .text)
                t.column("displayName", .text).notNull()
                t.column("biography", .text)
                t.column("genre", .text)
                t.column("country", .text)
                t.column("formedYear", .integer)
                t.column("portraitArtworkKey", .text)
                t.column("bannerArtworkKey", .text)
                t.column("musicBrainzArtistId", .text)
                t.column("isNegativeCache", .boolean).notNull().defaults(to: false)
                t.column("updatedAt", .datetime).notNull()
            }
        }

        return migrator
    }

    // MARK: - Core Track, Album & Artist Queries

    func fetchAllEffectiveTracks() throws -> [EffectiveTrack] {
        try dbWriter.read { db in
            let tracks = try TrackRecord
                .order(Column("sortTitle").asc, Column("trackNumber").asc)
                .fetchAll(db)
            return try hydrateEffectiveTracks(tracks, in: db)
        }
    }

    private func hydrateEffectiveTracks(_ tracks: [TrackRecord], in db: Database) throws -> [EffectiveTrack] {
        let overrides = try MetadataOverrideRecord.fetchAll(db)
        let favIds = try Int64.fetchSet(db, sql: "SELECT trackId FROM favorites")
        let overridesByTrackId = Dictionary(overrides.map { ($0.trackId, $0) }, uniquingKeysWith: { _, latest in latest })

        return tracks.compactMap { track in
            guard let tid = track.id else { return nil }
            return EffectiveTrack(
                raw: track,
                overrideRecord: overridesByTrackId[tid],
                isFavorite: favIds.contains(tid)
            )
        }
    }

    func fetchAlbums() throws -> [AlbumRecord] {
        try dbWriter.read { db in
            try AlbumRecord.order(Column("sortTitle").asc).fetchAll(db)
        }
    }

    func fetchArtists() throws -> [ArtistRecord] {
        try dbWriter.read { db in
            try ArtistRecord.order(Column("sortName").asc).fetchAll(db)
        }
    }

    func fetchTracks(forAlbumId albumId: Int64) throws -> [EffectiveTrack] {
        try dbWriter.read { db in
            let tracks = try TrackRecord
                .filter(Column("albumId") == albumId)
                .fetchAll(db)
            let hydrated = try hydrateEffectiveTracks(tracks, in: db)
            return hydrated.sorted { a, b in
                let dA = a.discNumber ?? 1
                let dB = b.discNumber ?? 1
                if dA != dB { return dA < dB }
                let tA = a.trackNumber ?? Int.max
                let tB = b.trackNumber ?? Int.max
                if tA != tB { return tA < tB }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        }
    }

    func fetchAlbums(forArtistId artistId: Int64, artistName: String) throws -> [AlbumRecord] {
        try dbWriter.read { db in
            try AlbumRecord
                .filter(Column("artistId") == artistId || Column("albumArtist") == artistName)
                .order(Column("year").desc, Column("sortTitle").asc)
                .fetchAll(db)
        }
    }

    func fetchTracks(forArtistId artistId: Int64, artistName: String) throws -> [EffectiveTrack] {
        try dbWriter.read { db in
            let allTracks = try TrackRecord.fetchAll(db)
            let hydrated = try hydrateEffectiveTracks(allTracks, in: db)
            let matched = hydrated.filter {
                $0.raw.artistId == artistId ||
                $0.artist.caseInsensitiveCompare(artistName) == .orderedSame ||
                $0.albumArtist.caseInsensitiveCompare(artistName) == .orderedSame
            }
            return matched.sorted { a, b in
                if a.raw.playCount != b.raw.playCount { return a.raw.playCount > b.raw.playCount }
                if a.album != b.album { return a.album.localizedCaseInsensitiveCompare(b.album) == .orderedAscending }
                return (a.trackNumber ?? Int.max) < (b.trackNumber ?? Int.max)
            }
        }
    }

    func fetchGenres() throws -> [GenreSummary] {
        try dbWriter.read { db in
            let rawTracks = try TrackRecord.fetchAll(db)
            let tracks = try hydrateEffectiveTracks(rawTracks, in: db)
            var grouped: [String: [EffectiveTrack]] = [:]
            for t in tracks {
                let g = (t.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let label = g.isEmpty ? "Unspecified Genre" : g
                grouped[label, default: []].append(t)
            }
            return grouped.map { name, list in
                let albumsCount = Set(list.map { $0.album }).count
                let art = list.compactMap { $0.artworkKey }.first
                return GenreSummary(
                    name: name,
                    trackCount: list.count,
                    albumCount: albumsCount,
                    representativeArtworkKey: art
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    // MARK: - Search (FTS5)

    func searchTracksFTS(_ query: String) throws -> [EffectiveTrack] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        return try dbWriter.read { db in
            let tracks: [TrackRecord]
            let ftsPattern: FTS5Pattern? =
                FTS5Pattern(matchingAllPrefixesIn: trimmed)
                ?? FTS5Pattern(matchingAllTokensIn: trimmed)
                ?? FTS5Pattern(matchingAnyTokenIn: trimmed)
            if let pattern = ftsPattern {
                let sql = """
                    SELECT tracks.*
                    FROM tracks
                    JOIN tracks_fts ON tracks_fts.rowid = tracks.id
                    WHERE tracks_fts MATCH ?
                    ORDER BY bm25(tracks_fts)
                    LIMIT 150
                """
                tracks = try TrackRecord.fetchAll(db, sql: sql, arguments: [pattern])
            } else {
                let likePattern = "%\(trimmed)%"
                tracks = try TrackRecord
                    .filter(
                        Column("title").like(likePattern) ||
                        Column("artist").like(likePattern) ||
                        Column("album").like(likePattern) ||
                        Column("composer").like(likePattern)
                    )
                    .limit(150)
                    .fetchAll(db)
            }

            return try hydrateEffectiveTracks(tracks, in: db)
        }
    }

    // MARK: - Favorites & Metadata Overrides

    func toggleFavorite(trackId: Int64) throws -> Bool {
        try dbWriter.write { db in
            if try FavoriteRecord.exists(db, key: trackId) {
                try FavoriteRecord.deleteOne(db, key: trackId)
                return false
            } else {
                let fav = FavoriteRecord(trackId: trackId, createdAt: Date())
                try fav.insert(db)
                return true
            }
        }
    }

    func fetchMetadataOverride(trackId: Int64) throws -> MetadataOverrideRecord? {
        try dbWriter.read { db in
            try MetadataOverrideRecord.fetchOne(db, key: trackId)
        }
    }

    func saveMetadataOverride(_ overrideRecord: MetadataOverrideRecord) throws {
        try dbWriter.write { db in
            var record = overrideRecord
            record.updatedAt = Date()
            try record.save(db)
        }
    }

    func clearMetadataOverride(forTrackId trackId: Int64) throws {
        try dbWriter.write { db in
            _ = try MetadataOverrideRecord.deleteOne(db, key: trackId)
        }
    }

    func deleteTrackRecord(trackId: Int64) throws {
        try dbWriter.write { db in
            _ = try TrackRecord.deleteOne(db, key: trackId)
        }
        try rebuildAlbumsAndArtists()
    }

    // MARK: - Standard & Smart Playlists

    func fetchPlaylistsWithTracks() throws -> [PlaylistWithTracks] {
        try dbWriter.read { db in
            let playlists = try PlaylistRecord.order(Column("sortOrder").asc, Column("updatedAt").desc).fetchAll(db)
            let allItems = try PlaylistItemRecord.order(Column("position").asc).fetchAll(db)
            let allTracks = try TrackRecord.fetchAll(db)
            let hydrated = try hydrateEffectiveTracks(allTracks, in: db)
            let trackById = Dictionary(hydrated.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            let itemsByPlaylist = Dictionary(grouping: allItems, by: { $0.playlistId })
            return playlists.compactMap { pl in
                guard let pid = pl.id else { return nil }
                if pl.isSmart, let rules = SmartPlaylistRules.decode(from: pl.smartRulesJSON) {
                    let smartMatched = SmartPlaylistEvaluator.evaluate(rules: rules, against: hydrated)
                    let addedMap = Dictionary(smartMatched.map { ($0.id, $0.raw.dateAdded) }, uniquingKeysWith: { first, _ in first })
                    return PlaylistWithTracks(playlist: pl, tracks: smartMatched, addedAtByTrackId: addedMap)
                } else {
                    let items = itemsByPlaylist[pid] ?? []
                    let tracks = items.compactMap { trackById[$0.trackId] }
                    var addedMap: [Int64: Date] = [:]
                    for item in items {
                        addedMap[item.trackId] = item.addedAt
                    }
                    return PlaylistWithTracks(playlist: pl, tracks: tracks, addedAtByTrackId: addedMap)
                }
            }
        }
    }

    @discardableResult
    func createPlaylist(
        name: String,
        details: String? = nil,
        customArtworkKey: String? = nil,
        initialTrackIds: [Int64] = []
    ) throws -> PlaylistRecord {
        try dbWriter.write { db in
            let now = Date()
            let nextSortOrder = (try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(sortOrder), -1) + 1 FROM playlists")) ?? 0
            var pl = PlaylistRecord(
                id: nil,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                details: details,
                isSmart: false,
                smartRulesJSON: nil,
                customArtworkKey: customArtworkKey,
                sortOrder: nextSortOrder,
                createdAt: now,
                updatedAt: now
            )
            try pl.insert(db)
            if let pid = pl.id {
                var seen = Set<Int64>()
                var pos = 0
                for tid in initialTrackIds where seen.insert(tid).inserted {
                    var item = PlaylistItemRecord(
                        id: nil,
                        playlistId: pid,
                        trackId: tid,
                        position: pos,
                        addedAt: now
                    )
                    try item.insert(db)
                    pos += 1
                }
            }
            return pl
        }
    }

    @discardableResult
    func createSmartPlaylist(
        name: String,
        details: String?,
        customArtworkKey: String? = nil,
        rules: SmartPlaylistRules
    ) throws -> PlaylistRecord {
        try dbWriter.write { db in
            let now = Date()
            let nextSortOrder = (try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(sortOrder), -1) + 1 FROM playlists")) ?? 0
            let trimmedDetails = details?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedDetails = (trimmedDetails?.isEmpty == false) ? trimmedDetails : rules.summaryDescription
            var pl = PlaylistRecord(
                id: nil,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                details: resolvedDetails,
                isSmart: true,
                smartRulesJSON: rules.encodeToJSON(),
                customArtworkKey: customArtworkKey,
                sortOrder: nextSortOrder,
                createdAt: now,
                updatedAt: now
            )
            try pl.insert(db)
            return pl
        }
    }

    func updatePlaylistsOrder(orderedPlaylistIds: [Int64]) throws {
        try dbWriter.write { db in
            for (idx, pid) in orderedPlaylistIds.enumerated() {
                try db.execute(
                    sql: "UPDATE playlists SET sortOrder = ? WHERE id = ?",
                    arguments: [idx, pid]
                )
            }
        }
    }

    func updateSmartPlaylist(
        id: Int64,
        name: String,
        details: String?,
        customArtworkKey: String? = nil,
        rules: SmartPlaylistRules
    ) throws {
        try dbWriter.write { db in
            let trimmedDetails = details?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedDetails = (trimmedDetails?.isEmpty == false) ? trimmedDetails : rules.summaryDescription
            try db.execute(
                sql: "UPDATE playlists SET name = ?, details = ?, customArtworkKey = ?, smartRulesJSON = ?, updatedAt = ? WHERE id = ?",
                arguments: [name, resolvedDetails, customArtworkKey, rules.encodeToJSON(), Date(), id]
            )
        }
    }

    func updatePlaylist(id: Int64, name: String, details: String?, customArtworkKey: String? = nil) throws {
        try dbWriter.write { db in
            try db.execute(
                sql: "UPDATE playlists SET name = ?, details = ?, customArtworkKey = ?, updatedAt = ? WHERE id = ?",
                arguments: [name, details, customArtworkKey, Date(), id]
            )
        }
    }

    func deletePlaylist(id: Int64) throws {
        try dbWriter.write { db in
            _ = try PlaylistRecord.deleteOne(db, key: id)
        }
    }

    /// Adds a track to a playlist if not already present. Returns `true` if inserted, `false` if duplicate.
    @discardableResult
    func addTrack(_ trackId: Int64, toPlaylist playlistId: Int64) throws -> Bool {
        try dbWriter.write { db in
            let alreadyExists = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM playlist_items WHERE playlistId = ? AND trackId = ?",
                arguments: [playlistId, trackId]
            ) ?? 0
            if alreadyExists > 0 {
                return false
            }

            let maxPos = try Int.fetchOne(
                db,
                sql: "SELECT COALESCE(MAX(position), -1) FROM playlist_items WHERE playlistId = ?",
                arguments: [playlistId]
            ) ?? -1
            let now = Date()
            var item = PlaylistItemRecord(
                id: nil,
                playlistId: playlistId,
                trackId: trackId,
                position: maxPos + 1,
                addedAt: now
            )
            try item.insert(db)
            try db.execute(
                sql: "UPDATE playlists SET updatedAt = ? WHERE id = ?",
                arguments: [now, playlistId]
            )
            return true
        }
    }

    func removeTrack(_ trackId: Int64, fromPlaylist playlistId: Int64) throws {
        try dbWriter.write { db in
            try db.execute(
                sql: "DELETE FROM playlist_items WHERE playlistId = ? AND trackId = ?",
                arguments: [playlistId, trackId]
            )
            try db.execute(
                sql: "UPDATE playlists SET updatedAt = ? WHERE id = ?",
                arguments: [Date(), playlistId]
            )
        }
    }

    func replacePlaylistTracks(playlistId: Int64, orderedTrackIds: [Int64]) throws {
        try dbWriter.write { db in
            let existingItems = try PlaylistItemRecord
                .filter(Column("playlistId") == playlistId)
                .fetchAll(db)
            var existingAddedAt: [Int64: Date] = [:]
            for item in existingItems where existingAddedAt[item.trackId] == nil {
                existingAddedAt[item.trackId] = item.addedAt
            }

            try db.execute(sql: "DELETE FROM playlist_items WHERE playlistId = ?", arguments: [playlistId])
            let now = Date()
            for (idx, tid) in orderedTrackIds.enumerated() {
                var item = PlaylistItemRecord(
                    id: nil,
                    playlistId: playlistId,
                    trackId: tid,
                    position: idx,
                    addedAt: existingAddedAt[tid] ?? now
                )
                try item.insert(db)
            }
            try db.execute(
                sql: "UPDATE playlists SET updatedAt = ? WHERE id = ?",
                arguments: [now, playlistId]
            )
        }
    }

    // MARK: - Playback History & Local Listening Recap

    func clearPlayHistory() throws {
        try dbWriter.write { db in
            try db.execute(sql: "DELETE FROM play_history")
            try db.execute(sql: "UPDATE tracks SET lastPlayedAt = NULL, playCount = 0")
        }
    }

    func recordPlayback(trackId: Int64, listenedSeconds: Double, wasBitPerfect: Bool) throws {
        try dbWriter.write { db in
            let now = Date()
            try db.execute(
                sql: "UPDATE tracks SET playCount = playCount + 1, lastPlayedAt = ? WHERE id = ?",
                arguments: [now, trackId]
            )
            var history = PlayHistoryRecord(
                id: nil,
                trackId: trackId,
                playedAt: now,
                listenedSeconds: listenedSeconds,
                wasBitPerfect: wasBitPerfect
            )
            try history.insert(db)
        }
    }

    func fetchListeningStats() throws -> ListeningStatsSummary {
        try dbWriter.read { db in
            let totalPlays = try PlayHistoryRecord.fetchCount(db)
            let totalSeconds = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(listenedSeconds), 0) FROM play_history") ?? 0
            let bpCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM play_history WHERE wasBitPerfect = 1") ?? 0
            let bpPercent = totalPlays > 0 ? Int((Double(bpCount) / Double(totalPlays) * 100.0).rounded()) : 100

            let topArtist = try String.fetchOne(
                db,
                sql: "SELECT artist FROM tracks WHERE playCount > 0 GROUP BY artist ORDER BY SUM(playCount) DESC LIMIT 1"
            )
            let topAlbum = try String.fetchOne(
                db,
                sql: "SELECT album FROM tracks WHERE playCount > 0 GROUP BY album ORDER BY SUM(playCount) DESC LIMIT 1"
            )
            let hiResCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM tracks WHERE isHiRes = 1") ?? 0
            let losslessCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM tracks WHERE isLossless = 1") ?? 0

            return ListeningStatsSummary(
                totalPlays: totalPlays,
                totalMinutesListened: Int((totalSeconds / 60.0).rounded()),
                bitPerfectPercentage: bpPercent,
                topArtist: topArtist,
                topAlbum: topAlbum,
                hiResTrackCount: hiResCount,
                losslessTrackCount: losslessCount
            )
        }
    }

    // MARK: - Album & Artist Index Rebuild

    func rebuildAlbumsAndArtists() throws {
        try dbWriter.write { db in
            try db.execute(sql: "DELETE FROM albums")
            try db.execute(sql: "DELETE FROM artists")

            let rawTracks = try TrackRecord.fetchAll(db)
            guard !rawTracks.isEmpty else { return }
            let tracks = try hydrateEffectiveTracks(rawTracks, in: db)

            var artistGroups: [String: [EffectiveTrack]] = [:]
            for track in tracks {
                let primaryArtist = track.raw.isCompilation ? "Various Artists" : (track.albumArtist.isEmpty ? track.artist : track.albumArtist)
                artistGroups[primaryArtist, default: []].append(track)
            }

            let existingArtistProfiles = (try? ArtistProfileRecord.fetchAll(db)) ?? []
            let portraitByNormalizedArtist = Dictionary(
                uniqueKeysWithValues: existingArtistProfiles.compactMap { profile -> (String, String)? in
                    guard let key = profile.portraitArtworkKey, !key.isEmpty else { return nil }
                    return (profile.normalizedName, key)
                }
            )

            var artistIdByName: [String: Int64] = [:]
            for (artistName, group) in artistGroups {
                let uniqueAlbums = Set(group.map { $0.album })
                let normalized = artistName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let artKey = portraitByNormalizedArtist[normalized] ?? group.compactMap { $0.artworkKey }.first
                let mbArtist = group.compactMap { $0.raw.musicBrainzArtistId }.first
                var record = ArtistRecord(
                    id: nil,
                    name: artistName,
                    sortName: Formatters.canonicalSortName(artistName),
                    musicBrainzArtistId: mbArtist,
                    albumCount: uniqueAlbums.count,
                    trackCount: group.count,
                    representativeArtworkKey: artKey
                )
                try record.insert(db)
                if let id = record.id {
                    artistIdByName[artistName] = id
                }
            }

            struct AlbumGroupKey: Hashable {
                let albumArtist: String
                let albumTitle: String
            }

            var albumGroups: [AlbumGroupKey: [EffectiveTrack]] = [:]
            for track in tracks {
                let effectiveAlbumArtist = track.raw.isCompilation ? "Various Artists" : (track.albumArtist.isEmpty ? track.artist : track.albumArtist)
                let key = AlbumGroupKey(albumArtist: effectiveAlbumArtist, albumTitle: track.album)
                albumGroups[key, default: []].append(track)
            }

            for (key, group) in albumGroups {
                let artistId = artistIdByName[key.albumArtist]
                let year = group.compactMap { $0.year }.first
                let genre = group.compactMap { $0.genre }.first
                let isCompilation = group.contains { $0.raw.isCompilation }
                let maxDisc = group.compactMap { $0.discNumber }.max() ?? 1
                let totalDuration = group.reduce(0.0) { $0 + $1.duration }
                let isHiRes = group.contains { $0.isHiRes }
                let isLossless = group.contains { $0.isLossless }
                let artKey = group.compactMap { $0.artworkKey }.first
                let dateAdded = group.map { $0.raw.dateAdded }.max() ?? Date()
                let mbAlbum = group.compactMap { $0.raw.musicBrainzAlbumId }.first
                let firstFolderPath = (group.first?.raw.absolutePathBookmarkHint as NSString?)?.deletingLastPathComponent

                var albumRecord = AlbumRecord(
                    id: nil,
                    title: key.albumTitle,
                    sortTitle: Formatters.canonicalSortName(key.albumTitle),
                    albumArtist: key.albumArtist,
                    sortAlbumArtist: Formatters.canonicalSortName(key.albumArtist),
                    artistId: artistId,
                    year: year,
                    genre: genre,
                    isCompilation: isCompilation,
                    discCount: max(1, maxDisc),
                    trackCount: group.count,
                    totalDuration: totalDuration,
                    isHiRes: isHiRes,
                    isLossless: isLossless,
                    artworkKey: artKey,
                    folderPath: firstFolderPath,
                    dateAdded: dateAdded,
                    musicBrainzAlbumId: mbAlbum
                )
                try albumRecord.insert(db)

                if let albumId = albumRecord.id {
                    let trackIds = group.compactMap { $0.raw.id }
                    for tid in trackIds {
                        try db.execute(
                            sql: "UPDATE tracks SET albumId = ?, artistId = ? WHERE id = ?",
                            arguments: [albumId, artistId, tid]
                        )
                    }
                }
            }
        }
    }

    // MARK: - Persistent Track Relink & Layered Artwork Persistence

    func relinkTrack(
        trackId: Int64,
        toFileURL fileURL: URL,
        folderId: Int64?,
        relativePath: String,
        fileSize: Int64,
        modifiedAt: TimeInterval,
        contentHash: String?,
        bookmarkData: Data? = nil
    ) throws {
        try dbWriter.write { db in
            try db.execute(
                sql: """
                    UPDATE tracks
                    SET folderId = ?,
                        relativePath = ?,
                        absolutePathBookmarkHint = ?,
                        fileName = ?,
                        fileSize = ?,
                        modifiedAt = ?,
                        contentHash = COALESCE(?, contentHash),
                        bookmarkData = COALESCE(?, bookmarkData),
                        isAvailable = 1
                    WHERE id = ?
                """,
                arguments: [
                    folderId,
                    relativePath,
                    fileURL.path,
                    fileURL.lastPathComponent,
                    fileSize,
                    modifiedAt,
                    contentHash,
                    bookmarkData,
                    trackId
                ]
            )
        }
        try rebuildAlbumsAndArtists()
    }

    func updateResolvedArtwork(forAlbumTitle albumTitle: String, artist: String, artworkKey: String) throws {
        try dbWriter.write { db in
            try db.execute(
                sql: """
                    UPDATE tracks
                    SET artworkKey = ?
                    WHERE (artworkKey IS NULL OR artworkKey = '')
                      AND LOWER(album) = LOWER(?)
                      AND (LOWER(albumArtist) = LOWER(?) OR LOWER(artist) = LOWER(?))
                """,
                arguments: [artworkKey, albumTitle, artist, artist]
            )
            try db.execute(
                sql: """
                    UPDATE albums
                    SET artworkKey = ?
                    WHERE (artworkKey IS NULL OR artworkKey = '')
                      AND LOWER(title) = LOWER(?)
                      AND LOWER(albumArtist) = LOWER(?)
                """,
                arguments: [artworkKey, albumTitle, artist]
            )
            try db.execute(
                sql: """
                    UPDATE artists
                    SET representativeArtworkKey = ?
                    WHERE (representativeArtworkKey IS NULL OR representativeArtworkKey = '')
                      AND LOWER(name) = LOWER(?)
                """,
                arguments: [artworkKey, artist]
            )
        }
    }

    func fetchAnimatedArtworkCache(lookupKey: String) throws -> AnimatedArtworkCacheRecord? {
        try dbWriter.read { db in
            try AnimatedArtworkCacheRecord.fetchOne(db, key: lookupKey)
        }
    }

    func saveAnimatedArtworkCache(_ record: AnimatedArtworkCacheRecord) throws {
        try dbWriter.write { db in
            try record.save(db)
        }
    }

    func clearAnimatedArtworkCache() throws {
        try dbWriter.write { db in
            try db.execute(sql: "DELETE FROM animated_artwork_cache")
        }
    }

    func fetchArtistProfile(normalizedName: String) throws -> ArtistProfileRecord? {
        try dbWriter.read { db in
            try ArtistProfileRecord.fetchOne(db, key: normalizedName)
        }
    }

    func fetchAllArtistProfiles() throws -> [String: ArtistProfileRecord] {
        try dbWriter.read { db in
            let all = try ArtistProfileRecord.fetchAll(db)
            return Dictionary(all.map { ($0.normalizedName, $0) }, uniquingKeysWith: { _, latest in latest })
        }
    }

    func saveArtistProfile(_ record: ArtistProfileRecord, overwriteArtistPortrait: Bool = true) throws {
        try dbWriter.write { db in
            try record.save(db)
            if let portraitKey = record.portraitArtworkKey, !portraitKey.isEmpty {
                if overwriteArtistPortrait {
                    try db.execute(
                        sql: """
                            UPDATE artists
                            SET representativeArtworkKey = ?,
                                musicBrainzArtistId = COALESCE(?, musicBrainzArtistId)
                            WHERE LOWER(name) = LOWER(?)
                        """,
                        arguments: [portraitKey, record.musicBrainzArtistId, record.displayName]
                    )
                } else {
                    try db.execute(
                        sql: """
                            UPDATE artists
                            SET representativeArtworkKey = COALESCE(NULLIF(representativeArtworkKey, ''), ?),
                                musicBrainzArtistId = COALESCE(?, musicBrainzArtistId)
                            WHERE LOWER(name) = LOWER(?)
                        """,
                        arguments: [portraitKey, record.musicBrainzArtistId, record.displayName]
                    )
                }
            }
        }
    }

    func clearArtistProfilesCache() throws {
        try dbWriter.write { db in
            try db.execute(sql: "DELETE FROM artist_profiles")
        }
    }
}
