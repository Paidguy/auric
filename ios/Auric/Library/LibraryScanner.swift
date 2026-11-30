import Foundation
import CryptoKit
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

/// Fast, deterministic SHA-256 content hasher for audio files.
/// Uses full-file hashing for files <= 4 MB and a deterministic 3-window + size SHA-256 digest
/// (first 128 KB + middle 128 KB + last 128 KB + exact fileSize) for larger lossless/Hi-Res files
/// so 100+ tracks hash in milliseconds off the main thread while remaining invariant across file moves/renames.
enum AudioFileHasher {
    private static let windowSize: Int = 128 * 1024
    private static let fullHashThreshold: Int64 = 4 * 1024 * 1024

    static func computeContentHash(for fileURL: URL, fileSize: Int64) -> String? {
        guard fileSize > 0 else { return nil }
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        var sizeLE = fileSize.littleEndian
        withUnsafeBytes(of: &sizeLE) { hasher.update(bufferPointer: $0) }

        do {
            if fileSize <= fullHashThreshold {
                while true {
                    let chunk = try handle.read(upToCount: windowSize) ?? Data()
                    if chunk.isEmpty { break }
                    hasher.update(data: chunk)
                }
            } else {
                // Window 1: Header + start of audio stream
                try handle.seek(toOffset: 0)
                if let head = try handle.read(upToCount: windowSize) {
                    hasher.update(data: head)
                }

                // Window 2: Midpoint audio frames
                let midOffset = UInt64(max(0, (fileSize / 2) - Int64(windowSize / 2)))
                try handle.seek(toOffset: midOffset)
                if let mid = try handle.read(upToCount: windowSize) {
                    hasher.update(data: mid)
                }

                // Window 3: Tail audio frames + trailing tags
                let tailOffset = UInt64(max(0, fileSize - Int64(windowSize)))
                try handle.seek(toOffset: tailOffset)
                if let tail = try handle.read(upToCount: windowSize) {
                    hasher.update(data: tail)
                }
            }
        } catch {
            return nil
        }

        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func normalizedIdentityToken(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
    }
}

/// Incremental background scanner actor that indexes 50k+ tracks off the main thread using
/// SHA-256 content hashing + metadata fingerprint matching so moved or re-imported tracks
/// reconnect to their permanent TrackRecord ID without losing playlists, favorites, or history.
actor LibraryScanner {
    private let database: AppDatabase
    private let artworkCache: ArtworkCache
    private var isCurrentlyScanning = false
    private var isCancellationRequested = false

    init(database: AppDatabase = .shared, artworkCache: ArtworkCache = .shared) {
        self.database = database
        self.artworkCache = artworkCache
    }

    func cancelCurrentScan() {
        isCancellationRequested = true
    }

    func scanFolders(
        resolvedFolders: [(folder: LibraryFolderRecord, url: URL)],
        onProgress: @Sendable @escaping (ScanProgress) -> Void
    ) async {
        guard !isCurrentlyScanning else { return }
        isCurrentlyScanning = true
        isCancellationRequested = false
        defer {
            isCurrentlyScanning = false
            isCancellationRequested = false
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
            if Task.isCancelled || isCancellationRequested { break }
            guard let folderId = folder.id else { continue }
            let rootPath = rootURL.standardizedFileURL.path

            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            while let nextObj = enumerator.nextObject() as? URL {
                if Task.isCancelled || isCancellationRequested { break }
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

        if Task.isCancelled || isCancellationRequested {
            onProgress(.idle)
            return
        }

        let totalCount = discovered.count
        onProgress(ScanProgress(
            isScanning: true,
            scannedFiles: 0,
            totalDiscovered: totalCount,
            currentFileName: totalCount == 0 ? "No audio files found" : "Checking incremental changes...",
            updatedTracks: 0
        ))

        struct ExistingTrackFingerprint: Sendable {
            let id: Int64
            let folderId: Int64?
            let relativePath: String
            let fileSize: Int64
            let modifiedAt: TimeInterval
            let dateAdded: Date
            let playCount: Int
            let lastPlayedAt: Date?
            let contentHash: String?
            let isAvailable: Bool
            let artworkKey: String?
            let normalizedTitle: String
            let normalizedArtist: String
            let normalizedAlbum: String
            let trackNumber: Int?
            let duration: Double
        }

        let allExistingTracks: [ExistingTrackFingerprint] = (try? await database.dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT id, folderId, relativePath, fileSize, modifiedAt, dateAdded,
                           playCount, lastPlayedAt, contentHash, isAvailable, artworkKey,
                           title, artist, album, trackNumber, duration
                    FROM tracks
                """
            )
            return rows.compactMap { row -> ExistingTrackFingerprint? in
                guard let id: Int64 = row["id"],
                      let relPath: String = row["relativePath"] else { return nil }
                let title: String = row["title"] ?? ""
                let artist: String = row["artist"] ?? ""
                let album: String = row["album"] ?? ""
                return ExistingTrackFingerprint(
                    id: id,
                    folderId: row["folderId"],
                    relativePath: relPath,
                    fileSize: row["fileSize"] ?? 0,
                    modifiedAt: row["modifiedAt"] ?? 0,
                    dateAdded: row["dateAdded"] ?? Date(),
                    playCount: row["playCount"] ?? 0,
                    lastPlayedAt: row["lastPlayedAt"],
                    contentHash: row["contentHash"],
                    isAvailable: row["isAvailable"] ?? true,
                    artworkKey: row["artworkKey"],
                    normalizedTitle: AudioFileHasher.normalizedIdentityToken(title),
                    normalizedArtist: AudioFileHasher.normalizedIdentityToken(artist),
                    normalizedAlbum: AudioFileHasher.normalizedIdentityToken(album),
                    trackNumber: row["trackNumber"],
                    duration: row["duration"] ?? 0
                )
            }
        }) ?? []

        var existingByPathKey: [String: ExistingTrackFingerprint] = [:]
        var existingByContentHash: [String: [ExistingTrackFingerprint]] = [:]
        for fp in allExistingTracks {
            if let fid = fp.folderId {
                existingByPathKey["\(fid)::\(fp.relativePath)"] = fp
            }
            if let hash = fp.contentHash, !hash.isEmpty {
                existingByContentHash[hash, default: []].append(fp)
            }
        }

        let discoveredPathKeys = Set(discovered.map { "\($0.folderId)::\($0.relativePath)" })

        var seenTrackIds = Set<Int64>()
        var reactivatedOrBackfilled: [(id: Int64, contentHash: String?)] = []
        var batchToPersist: [TrackRecord] = []
        var updatedCount = 0

        for (index, item) in discovered.enumerated() {
            if Task.isCancelled || isCancellationRequested { break }
            let pathKey = "\(item.folderId)::\(item.relativePath)"

            // Fast path: file at exact same folderId + relativePath with unchanged size & mtime
            if let existing = existingByPathKey[pathKey],
               existing.fileSize == item.fileSize,
               abs(existing.modifiedAt - item.modifiedAt) < 1.0 {
                seenTrackIds.insert(existing.id)
                if !existing.isAvailable || existing.contentHash == nil {
                    let computedHash = existing.contentHash ?? AudioFileHasher.computeContentHash(for: item.fileURL, fileSize: item.fileSize)
                    reactivatedOrBackfilled.append((id: existing.id, contentHash: computedHash))
                }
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

            let contentHash = AudioFileHasher.computeContentHash(for: item.fileURL, fileSize: item.fileSize)
            guard let meta = await MetadataExtractor.extract(from: item.fileURL, fileSize: item.fileSize) else {
                continue
            }

            // Persistent Track Identity Resolution:
            // 1. Exact folderId::relativePath match
            var matchedExisting: ExistingTrackFingerprint? = existingByPathKey[pathKey]

            // 2. Primary Identity: SHA-256 contentHash match against moved/unavailable or not-yet-claimed tracks
            if matchedExisting == nil, let hash = contentHash, let candidates = existingByContentHash[hash] {
                matchedExisting = candidates.first { candidate in
                    guard !seenTrackIds.contains(candidate.id) else { return false }
                    if let cid = candidate.folderId {
                        let candidatePathKey = "\(cid)::\(candidate.relativePath)"
                        return !candidate.isAvailable || !discoveredPathKeys.contains(candidatePathKey)
                    }
                    return true
                }
            }

            // 3. Secondary Identity: Normalized title + artist + album + trackNumber + duration (±1.5s)
            if matchedExisting == nil {
                let normTitle = AudioFileHasher.normalizedIdentityToken(meta.title)
                let normArtist = AudioFileHasher.normalizedIdentityToken(meta.artist)
                let normAlbum = AudioFileHasher.normalizedIdentityToken(meta.album)
                matchedExisting = allExistingTracks.first { candidate in
                    guard !seenTrackIds.contains(candidate.id) else { return false }
                    if let cid = candidate.folderId {
                        let candidatePathKey = "\(cid)::\(candidate.relativePath)"
                        if candidate.isAvailable && discoveredPathKeys.contains(candidatePathKey) {
                            return false
                        }
                    }
                    guard candidate.normalizedTitle == normTitle,
                          candidate.normalizedArtist == normArtist,
                          candidate.normalizedAlbum == normAlbum else {
                        return false
                    }
                    if let tA = candidate.trackNumber, let tB = meta.trackNumber, tA != tB {
                        return false
                    }
                    return abs(candidate.duration - meta.duration) <= 1.5
                }
            }

            if let matched = matchedExisting {
                seenTrackIds.insert(matched.id)
            }

            var artworkKey: String? = matchedExisting?.artworkKey
            if let artData = meta.embeddedArtworkData {
                artworkKey = await artworkCache.storeArtworkData(artData)
            }

            let record = TrackRecord(
                id: matchedExisting?.id,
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
                dateAdded: matchedExisting?.dateAdded ?? Date(),
                lastPlayedAt: matchedExisting?.lastPlayedAt,
                playCount: matchedExisting?.playCount ?? 0,
                contentHash: contentHash,
                isAvailable: true,
                bookmarkData: nil
            )

            batchToPersist.append(record)
            updatedCount += 1

            if batchToPersist.count >= 50 {
                let flushBatch = batchToPersist
                batchToPersist.removeAll(keepingCapacity: true)
                try? await persistTrackBatch(flushBatch)
            }

            onProgress(ScanProgress(
                isScanning: true,
                scannedFiles: index + 1,
                totalDiscovered: totalCount,
                currentFileName: item.fileURL.lastPathComponent,
                updatedTracks: updatedCount
            ))
        }

        if !batchToPersist.isEmpty {
            let flushBatch = batchToPersist
            try? await persistTrackBatch(flushBatch)
        }

        if !reactivatedOrBackfilled.isEmpty {
            let updates = reactivatedOrBackfilled
            try? await database.dbWriter.write { db in
                for item in updates {
                    try db.execute(
                        sql: "UPDATE tracks SET isAvailable = 1, contentHash = COALESCE(?, contentHash) WHERE id = ?",
                        arguments: [item.contentHash, item.id]
                    )
                }
            }
        }

        // Non-destructive missing file handling:
        // Never delete TrackRecord rows when files are moved out of a scanned folder!
        // Mark them isAvailable = 0 so playlists, favorites, overrides, and play_history remain 100% intact.
        if !Task.isCancelled && !isCancellationRequested {
            let scannedFolderIds = Set(resolvedFolders.compactMap { $0.folder.id })
            let missingTrackIds = allExistingTracks.compactMap { fp -> Int64? in
                guard let fid = fp.folderId,
                      scannedFolderIds.contains(fid),
                      !seenTrackIds.contains(fp.id) else {
                    return nil
                }
                return fp.id
            }

            if !missingTrackIds.isEmpty {
                try? await database.dbWriter.write { db in
                    for missingId in missingTrackIds {
                        try db.execute(
                            sql: "UPDATE tracks SET isAvailable = 0 WHERE id = ?",
                            arguments: [missingId]
                        )
                    }
                }
            }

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
        }

        onProgress(ScanProgress(
            isScanning: false,
            scannedFiles: totalCount,
            totalDiscovered: totalCount,
            currentFileName: "",
            updatedTracks: updatedCount
        ))
    }

    private func persistTrackBatch(_ batch: [TrackRecord]) async throws {
        try await database.dbWriter.write { db in
            for var record in batch {
                if let existingId = record.id {
                    // Remove any stale duplicate at the target (folderId, relativePath) with a different id
                    if let fid = record.folderId {
                        try db.execute(
                            sql: "DELETE FROM tracks WHERE folderId = ? AND relativePath = ? AND id != ? AND isAvailable = 0",
                            arguments: [fid, record.relativePath, existingId]
                        )
                    }
                    try record.update(db)
                } else {
                    try record.insert(db)
                }
            }
        }
    }
}
