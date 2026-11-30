import Foundation
import GRDB

@MainActor
final class FolderBookmarkManager {
    private let database: AppDatabase
    private var activeSecurityScopedURLs: [Int64: URL] = [:]

    init(database: AppDatabase = .shared) {
        self.database = database
    }

    /// Ensures the app's own Documents folder (exposed in the iOS Files app via UIFileSharingEnabled) is always registered
    /// and populates default subfolders (Music, Music/Hi-Res, Music/Albums, Playlists, Lyrics).
    func ensureDocumentsFolderRegistered() throws -> LibraryFolderRecord {
        let docsURL = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        createDefaultDocumentsHierarchy(at: docsURL)

        return try database.dbWriter.write { db in
            if let existing = try LibraryFolderRecord
                .filter(Column("isBuiltInDocuments") == true)
                .fetchOne(db) {
                return existing
            }
            var record = LibraryFolderRecord(
                id: nil,
                displayName: "On My iPhone — Auric",
                relativePathHint: docsURL.path,
                bookmarkData: nil,
                isBuiltInDocuments: true,
                lastScanDate: nil,
                isAvailable: true
            )
            try record.insert(db)
            return record
        }
    }

    /// Saves a folder selected via UIDocumentPickerViewController with a security-scoped bookmark
    /// and retains active security scope in memory so background scanning can access it immediately.
    func addExternalFolder(url: URL) throws -> LibraryFolderRecord {
        let didStart = url.startAccessingSecurityScopedResource()

        let bookmarkData: Data?
        if let minimal = try? url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            bookmarkData = minimal
        } else {
            bookmarkData = try? url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }

        let displayName = url.lastPathComponent.isEmpty ? "Music Folder" : url.lastPathComponent
        let record = try database.dbWriter.write { db -> LibraryFolderRecord in
            if var existing = try LibraryFolderRecord
                .filter(Column("relativePathHint") == url.path && Column("isBuiltInDocuments") == false)
                .fetchOne(db) {
                existing.bookmarkData = bookmarkData
                existing.isAvailable = true
                try existing.update(db)
                return existing
            }

            var record = LibraryFolderRecord(
                id: nil,
                displayName: displayName,
                relativePathHint: url.path,
                bookmarkData: bookmarkData,
                isBuiltInDocuments: false,
                lastScanDate: nil,
                isAvailable: true
            )
            try record.insert(db)
            return record
        }

        if let id = record.id {
            if didStart {
                activeSecurityScopedURLs[id] = url
            }
        }

        return record
    }

    func fetchFolders() -> [LibraryFolderRecord] {
        (try? database.dbWriter.read { db in
            try LibraryFolderRecord.order(Column("isBuiltInDocuments").desc, Column("displayName").asc).fetchAll(db)
        }) ?? []
    }

    func removeFolder(id: Int64) throws {
        if let activeURL = activeSecurityScopedURLs.removeValue(forKey: id) {
            activeURL.stopAccessingSecurityScopedResource()
        }
        try database.dbWriter.write { db in
            // Preserve all TrackRecord rows (and their playlist memberships, favorites, overrides, and play history)
            // by detaching folderId and marking them unavailable until re-linked or re-scanned in another folder.
            try db.execute(
                sql: "UPDATE tracks SET folderId = NULL, isAvailable = 0 WHERE folderId = ?",
                arguments: [id]
            )
            _ = try LibraryFolderRecord.deleteOne(db, key: id)
        }
        try database.rebuildAlbumsAndArtists()
    }

    /// Resolves the URL for a registered LibraryFolderRecord, refreshing stale bookmarks and updating availability for external drives.
    func resolveFolderURL(for folder: LibraryFolderRecord) -> URL? {
        if folder.isBuiltInDocuments {
            return try? FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        }

        guard let folderId = folder.id else { return nil }
        if let cachedURL = activeSecurityScopedURLs[folderId],
           FileManager.default.fileExists(atPath: cachedURL.path) {
            return cachedURL
        }

        guard let bookmarkData = folder.bookmarkData else {
            let directURL = URL(fileURLWithPath: folder.relativePathHint)
            if FileManager.default.fileExists(atPath: directURL.path) {
                markFolderAvailability(id: folderId, isAvailable: true)
                return directURL
            }
            markFolderAvailability(id: folderId, isAvailable: false)
            return nil
        }

        var isStale = false
        do {
            let resolvedURL = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            let started = resolvedURL.startAccessingSecurityScopedResource()
            let exists = FileManager.default.fileExists(atPath: resolvedURL.path)
            if !exists {
                if started { resolvedURL.stopAccessingSecurityScopedResource() }
                markFolderAvailability(id: folderId, isAvailable: false)
                return nil
            }

            activeSecurityScopedURLs[folderId] = resolvedURL

            if isStale, let refreshedData = try? resolvedURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                try? database.dbWriter.write { db in
                    try db.execute(
                        sql: "UPDATE library_folders SET bookmarkData = ?, relativePathHint = ?, isAvailable = 1 WHERE id = ?",
                        arguments: [refreshedData, resolvedURL.path, folderId]
                    )
                }
            } else {
                markFolderAvailability(id: folderId, isAvailable: true)
            }

            return resolvedURL
        } catch {
            AppLogger.library.warning("Could not resolve folder bookmark for \(folder.displayName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            markFolderAvailability(id: folderId, isAvailable: false)
            return nil
        }
    }

    /// Resolves the concrete on-disk URL for a TrackRecord.
    func resolveTrackURL(for track: TrackRecord) -> URL? {
        if let folderId = track.folderId,
           let folder = (try? database.dbWriter.read { db in try LibraryFolderRecord.fetchOne(db, key: folderId) }),
           let rootURL = resolveFolderURL(for: folder) {
            let candidate = rootURL.appendingPathComponent(track.relativePath)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        if let trackBookmark = track.bookmarkData {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: trackBookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                _ = resolved.startAccessingSecurityScopedResource()
                if FileManager.default.fileExists(atPath: resolved.path) {
                    return resolved
                }
            }
        }

        let directURL = URL(fileURLWithPath: track.absolutePathBookmarkHint)
        if FileManager.default.fileExists(atPath: directURL.path) {
            return directURL
        }
        return nil
    }

    private func markFolderAvailability(id: Int64, isAvailable: Bool) {
        try? database.dbWriter.write { db in
            try db.execute(
                sql: "UPDATE library_folders SET isAvailable = ? WHERE id = ?",
                arguments: [isAvailable, id]
            )
        }
    }

    /// Creates organized subfolders (Music, Hi-Res, Albums, Playlists, Lyrics) and starter guidance files.
    func createDefaultDocumentsHierarchy(at docsURL: URL) {
        let fileManager = FileManager.default

        let subdirectories = [
            docsURL.appendingPathComponent("Music", isDirectory: true),
            docsURL.appendingPathComponent("Music/Hi-Res", isDirectory: true),
            docsURL.appendingPathComponent("Music/Albums", isDirectory: true),
            docsURL.appendingPathComponent("Playlists", isDirectory: true),
            docsURL.appendingPathComponent("Lyrics", isDirectory: true)
        ]

        for directory in subdirectories {
            if !fileManager.fileExists(atPath: directory.path) {
                try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
            }
        }

        // Welcome & instruction files so directories are populated and visible immediately in Files app
        let welcomeFile = docsURL.appendingPathComponent("Welcome to Auric.txt")
        if !fileManager.fileExists(atPath: welcomeFile.path) {
            let content = """
            Welcome to Auric — Bit-Perfect Hi-Res Music Player for iOS

            How to add music from the Files app:
            1. Copy or move your audio files (FLAC, ALAC, WAV, AIFF, MP3, AAC) directly into this folder or the "Music" folder.
            2. You can organize albums by artist inside "Music/Albums/Artist Name/Album Name".
            3. Drop 24-bit / 96 kHz or 192 kHz lossless files into "Music/Hi-Res" for bit-perfect playback.
            4. Place standard .m3u or .m3u8 playlist files in the "Playlists" folder.
            5. Place synchronized .lrc or .ttml lyrics files in the "Lyrics" folder.

            Auric automatically discovers and indexes any files added here with bit-perfect fidelity and zero DSP.
            """
            try? content.write(to: welcomeFile, atomically: true, encoding: .utf8)
        }

        let musicReadme = docsURL.appendingPathComponent("Music/Drop Music Here.txt")
        if !fileManager.fileExists(atPath: musicReadme.path) {
            let content = """
            Drop your audio files here!
            Supported formats:
            • FLAC (up to 24-bit / 192 kHz)
            • Apple Lossless (ALAC / M4A)
            • WAV & AIFF (Linear PCM)
            • MP3 & AAC

            Auric scans all subfolders recursively.
            """
            try? content.write(to: musicReadme, atomically: true, encoding: .utf8)
        }

        let playlistsReadme = docsURL.appendingPathComponent("Playlists/Place Playlists Here.txt")
        if !fileManager.fileExists(atPath: playlistsReadme.path) {
            let content = """
            Place .m3u or .m3u8 playlist files here. Auric will match tracks to your local library.
            """
            try? content.write(to: playlistsReadme, atomically: true, encoding: .utf8)
        }

        let lyricsReadme = docsURL.appendingPathComponent("Lyrics/Place Synced Lyrics Here.txt")
        if !fileManager.fileExists(atPath: lyricsReadme.path) {
            let content = """
            Place external .lrc (standard/word-synced) or .ttml lyrics files here, named to match your songs.
            """
            try? content.write(to: lyricsReadme, atomically: true, encoding: .utf8)
        }
    }
}
