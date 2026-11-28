import Foundation
import Observation
import SwiftUI

struct AuricToast: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let systemImage: String
    let isError: Bool
}

@Observable
@MainActor
final class AppState {
    var database: AppDatabase
    var bookmarkManager: FolderBookmarkManager
    var scanner: LibraryScanner
    var audioEngine: AudioPlayerEngine

    var folders: [LibraryFolderRecord] = []
    var tracks: [EffectiveTrack] = []
    var albums: [AlbumRecord] = []
    var artists: [ArtistRecord] = []
    var playlists: [PlaylistWithTracks] = []
    var genres: [GenreSummary] = []

    var currentLyrics: LyricsDocument?
    var scanProgress: ScanProgress = .idle
    var isNowPlayingPresented: Bool = false
    var recentSearches: [String] = []
    var activeToast: AuricToast?
    private var toastDismissTask: Task<Void, Never>?

    // MARK: - Essential User Preference

    var appearanceMode: AppAppearanceMode = .system {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "auric.appearanceMode") }
    }

    // MARK: - Computed Library Collections

    var favoriteTracks: [EffectiveTrack] {
        tracks.filter { $0.isFavorite }
    }

    var recentlyAddedTracks: [EffectiveTrack] {
        tracks.sorted { $0.raw.dateAdded > $1.raw.dateAdded }
    }

    var recentlyPlayedTracks: [EffectiveTrack] {
        tracks
            .filter { $0.raw.lastPlayedAt != nil }
            .sorted { ($0.raw.lastPlayedAt ?? .distantPast) > ($1.raw.lastPlayedAt ?? .distantPast) }
    }

    var recentlyAddedAlbums: [AlbumRecord] {
        albums.sorted { $0.dateAdded > $1.dateAdded }
    }

    init(database: AppDatabase = .shared) {
        self.database = database
        self.bookmarkManager = FolderBookmarkManager(database: database)
        self.scanner = LibraryScanner(database: database, artworkCache: .shared)
        self.audioEngine = AudioPlayerEngine()

        let defaults = UserDefaults.standard
        if let rawTheme = defaults.string(forKey: "auric.appearanceMode"),
           let mode = AppAppearanceMode(rawValue: rawTheme) {
            self.appearanceMode = mode
        }
        self.recentSearches = defaults.stringArray(forKey: "auric.recentSearches") ?? []

        self.audioEngine.onResolveTrackURL = { [weak bookmarkManager] trackRecord in
            bookmarkManager?.resolveTrackURL(for: trackRecord)
        }
        self.audioEngine.onTrackFinishedListening = { [weak self] trackId, seconds, bitPerfect in
            guard let self else { return }
            try? self.database.recordPlayback(trackId: trackId, listenedSeconds: seconds, wasBitPerfect: bitPerfect)
            self.tracks = (try? self.database.fetchAllEffectiveTracks()) ?? self.tracks
            self.playlists = (try? self.database.fetchPlaylistsWithTracks()) ?? self.playlists
        }
        self.audioEngine.onTrackChanged = { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadLyricsForCurrentTrack()
            }
        }
        self.audioEngine.onQueueToast = { [weak self] message, icon in
            self?.showToast(message, systemImage: icon)
        }

        bootstrap()
    }

    func showToast(_ message: String, systemImage: String, isError: Bool = false) {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            activeToast = AuricToast(message: message, systemImage: systemImage, isError: isError)
        }
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: isError ? 3_600_000_000 : 2_100_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) {
                self?.activeToast = nil
            }
        }
    }

    func dismissToast() {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            activeToast = nil
        }
    }

    private func bootstrap() {
        _ = try? bookmarkManager.ensureDocumentsFolderRegistered()
        reloadFromDatabase()
        audioEngine.restorePersistedQueue(from: tracks)
        rescanAllFolders()
    }

    func reloadFromDatabase() {
        folders = bookmarkManager.fetchFolders()
        tracks = (try? database.fetchAllEffectiveTracks()) ?? []
        albums = (try? database.fetchAlbums()) ?? []
        artists = (try? database.fetchArtists()) ?? []
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
        genres = (try? database.fetchGenres()) ?? []
    }

    func loadLyricsForCurrentTrack() async {
        guard let track = audioEngine.currentTrack else {
            currentLyrics = nil
            return
        }
        let resolvedURL = bookmarkManager.resolveTrackURL(for: track.raw)
        currentLyrics = await DefaultLyricsManager.shared.resolveLyrics(
            for: track,
            fileURL: resolvedURL
        )
    }

    // MARK: - Folders & Scanning

    func addExternalFolderAndScan(url: URL) {
        do {
            let folder = try bookmarkManager.addExternalFolder(url: url)
            reloadFromDatabase()
            showToast("Added \"\(folder.displayName)\"", systemImage: "folder.badge.plus")
            rescanAllFolders()
        } catch {
            AppLogger.library.error("Failed to add external folder: \(error.localizedDescription, privacy: .public)")
            showToast("Could not access folder", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func removeFolder(id: Int64) {
        do {
            try bookmarkManager.removeFolder(id: id)
            reloadFromDatabase()
            showToast("Folder Removed", systemImage: "folder.badge.minus")
        } catch {
            AppLogger.library.error("Failed to remove folder: \(error.localizedDescription, privacy: .public)")
            showToast("Could not remove folder", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func rescanAllFolders() {
        Task {
            await rescanAllFoldersAsync()
        }
    }

    func rescanAllFoldersAsync() async {
        let currentFolders = bookmarkManager.fetchFolders()
        var resolvedPairs: [(folder: LibraryFolderRecord, url: URL)] = []
        for folder in currentFolders {
            if let resolvedURL = bookmarkManager.resolveFolderURL(for: folder) {
                resolvedPairs.append((folder: folder, url: resolvedURL))
            }
        }
        folders = bookmarkManager.fetchFolders()

        await scanner.scanFolders(resolvedFolders: resolvedPairs) { [weak self] progress in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.scanProgress = progress
                if !progress.isScanning {
                    self.reloadFromDatabase()
                    self.audioEngine.restorePersistedQueue(from: self.tracks)
                }
            }
        }
    }

    // MARK: - Favorites & Metadata Overrides

    func toggleFavorite(for track: EffectiveTrack) {
        guard let tid = track.raw.id else { return }
        if let newFav = try? database.toggleFavorite(trackId: tid) {
            if let idx = tracks.firstIndex(where: { $0.id == tid }) {
                tracks[idx].isFavorite = newFav
            }
            if audioEngine.currentTrack?.id == tid {
                audioEngine.currentTrack?.isFavorite = newFav
            }
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? playlists
            showToast(newFav ? "Favorited" : "Removed from Favorites", systemImage: newFav ? "star.fill" : "star.slash")
        }
    }

    func saveMetadataOverride(_ overrideRecord: MetadataOverrideRecord) {
        do {
            try database.saveMetadataOverride(overrideRecord)
            try? database.rebuildAlbumsAndArtists()
            reloadFromDatabase()
            if let currentId = audioEngine.currentTrack?.id,
               let updated = tracks.first(where: { $0.id == currentId }) {
                audioEngine.currentTrack = updated
            }
        } catch {
            AppLogger.database.error("Failed to save metadata override: \(error.localizedDescription, privacy: .public)")
        }
    }

    func resetMetadataOverride(for track: EffectiveTrack) {
        do {
            try database.clearMetadataOverride(forTrackId: track.id)
            try? database.rebuildAlbumsAndArtists()
            reloadFromDatabase()
            if let currentId = audioEngine.currentTrack?.id,
               let updated = tracks.first(where: { $0.id == currentId }) {
                audioEngine.currentTrack = updated
            }
        } catch {
            AppLogger.database.error("Failed to reset metadata override: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Playlists

    func createPlaylist(name: String, details: String? = nil, initialTrackIds: [Int64] = []) {
        _ = try? database.createPlaylist(name: name, details: details, initialTrackIds: initialTrackIds)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func createSmartPlaylist(name: String, rules: SmartPlaylistRules) {
        _ = try? database.createSmartPlaylist(name: name, details: rules.summaryDescription, rules: rules)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func updateSmartPlaylist(id: Int64, name: String, rules: SmartPlaylistRules) {
        try? database.updateSmartPlaylist(id: id, name: name, details: rules.summaryDescription, rules: rules)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func updatePlaylist(id: Int64, name: String, details: String?) {
        try? database.updatePlaylist(id: id, name: name, details: details)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func deletePlaylist(id: Int64) {
        try? database.deletePlaylist(id: id)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func addTrack(_ trackId: Int64, toPlaylist playlistId: Int64) {
        try? database.addTrack(trackId, toPlaylist: playlistId)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
        showToast("Added to Playlist", systemImage: "text.badge.plus")
    }

    func replacePlaylistTracks(playlistId: Int64, orderedTrackIds: [Int64]) {
        try? database.replacePlaylistTracks(playlistId: playlistId, orderedTrackIds: orderedTrackIds)
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
    }

    func importM3UPlaylist(from url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }
        let content = (try? String(contentsOf: url, encoding: .utf8))
            ?? (try? String(contentsOf: url, encoding: .isoLatin1))
        guard let content else { return }

        let fallbackName = url.deletingPathExtension().lastPathComponent
        let parsed = M3UPlaylistCodec.parseM3U(content: content, availableTracks: tracks)
        let title = parsed.name ?? (fallbackName.isEmpty ? "Imported Playlist" : fallbackName)
        createPlaylist(name: title, details: "Imported from \(url.lastPathComponent)", initialTrackIds: parsed.matchedTrackIds)
    }

    // MARK: - Search History

    func recordRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 10 {
            recentSearches = Array(recentSearches.prefix(10))
        }
        UserDefaults.standard.set(recentSearches, forKey: "auric.recentSearches")
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
        UserDefaults.standard.removeObject(forKey: "auric.recentSearches")
    }

    // MARK: - Open in Auric

    func importAudioFiles(urls: [URL]) {
        for url in urls {
            handleIncomingFileURL(url, rescanAfterImport: false)
        }
        if !urls.isEmpty {
            rescanAllFolders()
        }
    }

    func handleIncomingFileURL(_ url: URL, rescanAfterImport: Bool = true) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let docsURL = try FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let importedDir = docsURL.appendingPathComponent("Imported", isDirectory: true)
            try FileManager.default.createDirectory(at: importedDir, withIntermediateDirectories: true)

            let baseName = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            var destURL = importedDir.appendingPathComponent(url.lastPathComponent)
            var collisionIndex = 2
            while FileManager.default.fileExists(atPath: destURL.path) {
                let existingSize = (try? FileManager.default.attributesOfItem(atPath: destURL.path)[.size] as? NSNumber)?.int64Value
                let incomingSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
                if existingSize != nil && existingSize == incomingSize {
                    break
                }
                let uniqueName = ext.isEmpty ? "\(baseName) \(collisionIndex)" : "\(baseName) \(collisionIndex).\(ext)"
                destURL = importedDir.appendingPathComponent(uniqueName)
                collisionIndex += 1
            }

            if !FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.copyItem(at: url, to: destURL)
            }
            showToast("Imported \(destURL.lastPathComponent)", systemImage: "square.and.arrow.down")
            if rescanAfterImport {
                rescanAllFolders()
            }
        } catch {
            AppLogger.app.error("Failed to import opened file \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            showToast("Could not import audio file", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func importAudioFiles(urls: [URL]) {
        guard !urls.isEmpty else { return }
        var importedCount = 0

        for url in urls {
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let docsURL = try FileManager.default.url(
                    for: .documentDirectory,
                    in: .userDomainMask,
                    appropriateFor: nil,
                    create: true
                )
                let importedDir = docsURL.appendingPathComponent("Imported", isDirectory: true)
                try FileManager.default.createDirectory(at: importedDir, withIntermediateDirectories: true)

                let baseName = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension
                var destURL = importedDir.appendingPathComponent(url.lastPathComponent)
                var collisionIndex = 2
                while FileManager.default.fileExists(atPath: destURL.path) {
                    let existingSize = (try? FileManager.default.attributesOfItem(atPath: destURL.path)[.size] as? NSNumber)?.int64Value
                    let incomingSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
                    if existingSize != nil && existingSize == incomingSize {
                        break
                    }
                    let uniqueName = ext.isEmpty ? "\(baseName) \(collisionIndex)" : "\(baseName) \(collisionIndex).\(ext)"
                    destURL = importedDir.appendingPathComponent(uniqueName)
                    collisionIndex += 1
                }

                if !FileManager.default.fileExists(atPath: destURL.path) {
                    try FileManager.default.copyItem(at: url, to: destURL)
                }
                importedCount += 1
            } catch {
                AppLogger.app.error("Failed to import file \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        if importedCount > 0 {
            showToast(
                importedCount == 1 ? "Imported 1 Audio File" : "Imported \(importedCount) Audio Files",
                systemImage: "square.and.arrow.down"
            )
            rescanAllFolders()
        } else {
            showToast("Could not import audio files", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    // MARK: - Reset Essential Settings

    func resetSettingsToDefault() {
        appearanceMode = .system
        audioEngine.bitPerfectMode = true
        audioEngine.gaplessEnabled = true
        audioEngine.replayGainEnabled = false
        audioEngine.eqEnabled = false
        audioEngine.eqPreset = .flat
        audioEngine.preampGainDb = 0.0
        audioEngine.crossfadeEnabled = false
        audioEngine.crossfadeSeconds = 4.0
    }
}
