import Foundation
import GRDB

struct ScanProgress: Sendable, Equatable {
    var isScanning: Bool
    var scannedFiles: Int
    var totalDiscovered: Int
    var currentFileName: String
    var updatedTracks: Int

    static let idle = ScanProgress(
        isScanning: false,
        scannedFiles: 0,
        totalDiscovered: 0,
        currentFileName: "",
        updatedTracks: 0
    )
}

/// Incremental background scanner actor that indexes 50k+ tracks off the main thread using mtime + fileSize diffing.
actor LibraryScanner {
    private let database: AppDatabase
    private let artworkCache: ArtworkCache
    private var isCurrentlyScanning = false

    init(database: AppDatabase = .shared, artworkCache: ArtworkCache = .shared) {
        self.database = database
        self.artworkCache = artworkCache
    }

    func scanFolders(
        resolvedFolders: [(folder: LibraryFolderRecord, url: URL)],
        onProgress: @Sendable @escaping (ScanProgress) -> Void
    ) async {
        guard !isCurrentlyScanning else { return }
        isCurrentlyScanning = true
        defer {
            isCurrentlyScanning = false
        }

        onProgress(ScanProgress(
            isScanning: true,
            scannedFiles: 0,
            totalDiscovered: 0,
            currentFileName: "Enumerating audio files...",
            updatedTracks: 0
        ))

        struct DiscoveredAudioFile: Sendable {
            let folderId: Int64
            let rootURL: URL
            let fileURL: URL
            let relativePath: String
            let fileSize: Int64
            let modifiedAt: TimeInterval
        }

        var discovered: [DiscoveredAudioFile] = []
        let fm = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        for (folder, rootURL) in resolvedFolders {
            guard let folderId = folder.id else { continue }
            let rootPath = rootURL.standardizedFileURL.path

            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            while let nextObj = enumerator.nextObject() as? URL {
                let ext = nextObj.pathExtension.lowercased()
                guard AudioFileSupportKind.classify(fileExtension: ext) != nil else { continue }
                guard let values = try? nextObj.resourceValues(forKeys: resourceKeys),
                      values.isRegularFile == true else { continue }

                let size = Int64(values.fileSize ?? 0)
                let mtime = values.contentModificationDate?.timeIntervalSince1970 ?? 0
                let fullPath = nextObj.standardizedFileURL.path
                var relPath = fullPath
                if fullPath.hasPrefix(rootPath) {
                    relPath = String(fullPath.dropFirst(rootPath.count))
                    while relPath.hasPrefix("/") {
                        relPath.removeFirst()
                    }
                }

                discovered.append(DiscoveredAudioFile(
                    folderId: folderId,
                    rootURL: rootURL,
                    fileURL: nextObj,
                    relativePath: relPath,
                    fileSize: size,
                    modifiedAt: mtime
                ))
            }
        }

        let totalCount = discovered.count
        onProgress(ScanProgress(
            isScanning: true,
            scannedFiles: 0,
            totalDiscovered: totalCount,
            currentFileName: totalCount == 0 ? "No audio files found" : "Checking incremental changes...",
            updatedTracks: 0
        ))

        // Fetch existing (folderId, relativePath) -> (id, fileSize, modifiedAt, dateAdded, playCount, lastPlayedAt)
        struct ExistingTrackFingerprint: Sendable {
            let id: Int64
            let fileSize: Int64
            let modifiedAt: TimeInterval
            let dateAdded: Date
            let playCount: Int
            let lastPlayedAt: Date?
        }

        let existingMap: [String: ExistingTrackFingerprint] = (try? await database.dbWriter.read { db in
            var map: [String: ExistingTrackFingerprint] = [:]
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT id, folderId, relativePath, fileSize, modifiedAt, dateAdded, playCount, lastPlayedAt FROM tracks"
            )
            for row in rows {
                guard let id: Int64 = row["id"],
                      let folderId: Int64 = row["folderId"],
                      let relPath: String = row["relativePath"] else { continue }
                let key = "\(folderId)::\(relPath)"
                map[key] = ExistingTrackFingerprint(
                    id: id,
                    fileSize: row["fileSize"] ?? 0,
                    modifiedAt: row["modifiedAt"] ?? 0,
                    dateAdded: row["dateAdded"] ?? Date(),
                    playCount: row["playCount"] ?? 0,
                    lastPlayedAt: row["lastPlayedAt"]
                )
            }
            return map
        }) ?? [:]

        var seenKeys = Set<String>()
        var batchToUpsert: [TrackRecord] = []
        var updatedCount = 0

        for (index, item) in discovered.enumerated() {
            let key = "\(item.folderId)::\(item.relativePath)"
            seenKeys.insert(key)

            if let existing = existingMap[key],
               existing.fileSize == item.fileSize,
               abs(existing.modifiedAt - item.modifiedAt) < 1.0 {
                // File unchanged — skip re-parsing metadata
                if index % 40 == 0 || index + 1 == totalCount {
                    onProgress(ScanProgress(
                        isScanning: true,
                        scannedFiles: index + 1,
                        totalDiscovered: totalCount,
                        currentFileName: item.fileURL.lastPathComponent,
                        updatedTracks: updatedCount
                    ))
                }
                continue
            }

            guard let meta = await MetadataExtractor.extract(from: item.fileURL, fileSize: item.fileSize) else {
                continue
            }

            var artworkKey: String?
            if let artData = meta.embeddedArtworkData {
                artworkKey = await artworkCache.storeArtworkData(artData)
            }

            let existing = existingMap[key]
            let record = TrackRecord(
                id: existing?.id,
                folderId: item.folderId,
                relativePath: item.relativePath,
                absolutePathBookmarkHint: item.fileURL.path,
                fileName: item.fileURL.lastPathComponent,
                fileSize: item.fileSize,
                modifiedAt: item.modifiedAt,
                title: meta.title,
                sortTitle: Formatters.canonicalSortName(meta.title),
                artist: meta.artist,
                sortArtist: Formatters.canonicalSortName(meta.artist),
                albumArtist: meta.albumArtist,
                sortAlbumArtist: Formatters.canonicalSortName(meta.albumArtist),
                album: meta.album,
                sortAlbum: Formatters.canonicalSortName(meta.album),
                albumId: nil,
                artistId: nil,
                trackNumber: meta.trackNumber,
                trackTotal: meta.trackTotal,
                discNumber: meta.discNumber,
                discTotal: meta.discTotal,
                year: meta.year,
                genre: meta.genre,
                composer: meta.composer,
                comment: meta.comment,
                isCompilation: meta.isCompilation,
                replayGainTrackDb: meta.replayGainTrackDb,
                replayGainAlbumDb: meta.replayGainAlbumDb,
                musicBrainzTrackId: meta.musicBrainzTrackId,
                musicBrainzAlbumId: meta.musicBrainzAlbumId,
                musicBrainzArtistId: meta.musicBrainzArtistId,
                duration: meta.duration,
                codec: meta.codec,
                bitDepth: meta.bitDepth,
                sampleRate: meta.sampleRate,
                channels: meta.channels,
                bitrateKbps: meta.bitrateKbps,
                isLossless: meta.isLossless,
                isHiRes: meta.isHiRes,
                isSupported: meta.isSupported,
                unsupportedReason: meta.unsupportedReason,
                artworkKey: artworkKey,
                embeddedLyrics: meta.embeddedLyrics,
                dateAdded: existing?.dateAdded ?? Date(),
                lastPlayedAt: existing?.lastPlayedAt,
                playCount: existing?.playCount ?? 0
            )

            batchToUpsert.append(record)
            updatedCount += 1

            if batchToUpsert.count >= 50 {
                let flushBatch = batchToUpsert
                batchToUpsert.removeAll(keepingCapacity: true)
                try? await database.dbWriter.write { db in
                    for var r in flushBatch {
                        try r.save(db)
                    }
                }
            }

            onProgress(ScanProgress(
                isScanning: true,
                scannedFiles: index + 1,
                totalDiscovered: totalCount,
                currentFileName: item.fileURL.lastPathComponent,
                updatedTracks: updatedCount
            ))
        }

        if !batchToUpsert.isEmpty {
            let flushBatch = batchToUpsert
            try? await database.dbWriter.write { db in
                for var r in flushBatch {
                    try r.save(db)
                }
            }
        }

        // Prune removed files only from folders that are currently available & scanned
        let scannedFolderIds = Set(resolvedFolders.compactMap { $0.folder.id })
        let removedTrackIds = existingMap.compactMap { (key, fp) -> Int64? in
            guard let fidStr = key.components(separatedBy: "::").first,
                  let fid = Int64(fidStr),
                  scannedFolderIds.contains(fid),
                  !seenKeys.contains(key) else {
                return nil
            }
            return fp.id
        }

        if !removedTrackIds.isEmpty {
            try? await database.dbWriter.write { db in
                _ = try TrackRecord.deleteAll(db, keys: removedTrackIds)
            }
        }

        // Update folder lastScanDate and rebuild Albums + Artists index
        let now = Date()
        try? await database.dbWriter.write { db in
            for fid in scannedFolderIds {
                try db.execute(
                    sql: "UPDATE library_folders SET lastScanDate = ? WHERE id = ?",
                    arguments: [now, fid]
                )
            }
        }

        try? database.rebuildAlbumsAndArtists()

        onProgress(ScanProgress(
            isScanning: false,
            scannedFiles: totalCount,
            totalDiscovered: totalCount,
            currentFileName: "",
            updatedTracks: updatedCount
        ))
    }
}
