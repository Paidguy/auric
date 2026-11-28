import Foundation
import Observation
import SwiftUI

struct DuplicateTrackGroup: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var artist: String
    var tracks: [EffectiveTrack]
}

struct AuricBackupPayload: Codable, Sendable {
    var version: Int = 1
    var exportedAt: Date = Date()
    var appearanceMode: String
    var accentColor: String
    var artworkMotionStyle: String
    var artworkCornerStyle: String
    var nowPlayingLayout: String
    var backdropStyle: String
    var scrubberStyle: String
    var visualizerStyle: String
    var libraryDensity: String
    var albumGridColumns: Int
    var miniPlayerStyle: String
    var lyricsAlignment: String
    var lyricsTextSize: String
    var blurInactiveLyrics: Bool
    var wordSyncedLyricsEnabled: Bool
    var enable3DTouchTilt: Bool
    var showQualityBadgesInLists: Bool
    var showTrackNumbersInLists: Bool
    var hapticIntensity: String
    var bitPerfectMode: Bool
    var eqEnabled: Bool
    var eqPreset: String
    var customEQGainsDb: [Float]
    var preampGainDb: Float
    var crossfadeEnabled: Bool
    var crossfadeSeconds: Double
    var lyricsProviders: [LyricsProviderConfigItem]?
    var metadataProviders: [MetadataProviderConfigItem]?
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
    var listeningStats: ListeningStatsSummary = ListeningStatsSummary()

    var currentLyrics: LyricsDocument?
    var lastLyricsWaterfallTrace: [ProviderWaterfallStep] = []
    var lastMetadataWaterfallTrace: [ProviderWaterfallStep] = []
    var scanProgress: ScanProgress = .idle
    var isNowPlayingPresented: Bool = false
    var recentSearches: [String] = []

    // MARK: - Mornye Provider Priority & Extension Registry State

    var lyricsProviders: [LyricsProviderConfigItem] = LyricsProviderConfigItem.defaultProviders {
        didSet {
            if let data = try? JSONEncoder().encode(lyricsProviders) {
                UserDefaults.standard.set(data, forKey: "auric.lyricsProviders.v1")
            }
        }
    }
    var metadataProviders: [MetadataProviderConfigItem] = MetadataProviderConfigItem.defaultProviders {
        didSet {
            if let data = try? JSONEncoder().encode(metadataProviders) {
                UserDefaults.standard.set(data, forKey: "auric.metadataProviders.v1")
            }
        }
    }
    var installedExtensions: [MornyeExtensionManifest] = MornyeExtensionManifest.defaultRegistry
    var preferLocalSidecarLyrics: Bool = true {
        didSet { UserDefaults.standard.set(preferLocalSidecarLyrics, forKey: "auric.preferLocalSidecarLyrics") }
    }

    // MARK: - Expanded User Preferences & Customisation Studio

    var appearanceMode: AppAppearanceMode = .oledBlack {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "auric.appearanceMode") }
    }
    var accentColor: AppAccentColor = .crimson {
        didSet { UserDefaults.standard.set(accentColor.rawValue, forKey: "auric.accentColor") }
    }
    var artworkMotionStyle: ArtworkMotionStyle = .livingVinyl {
        didSet { UserDefaults.standard.set(artworkMotionStyle.rawValue, forKey: "auric.artworkMotionStyle") }
    }
    var artworkCornerStyle: ArtworkCornerStyle = .standard {
        didSet { UserDefaults.standard.set(artworkCornerStyle.rawValue, forKey: "auric.artworkCornerStyle") }
    }
    var nowPlayingLayout: NowPlayingLayoutStyle = .classicStudio {
        didSet { UserDefaults.standard.set(nowPlayingLayout.rawValue, forKey: "auric.nowPlayingLayout") }
    }
    var backdropStyle: NowPlayingBackdropStyle = .fluidMesh {
        didSet { UserDefaults.standard.set(backdropStyle.rawValue, forKey: "auric.backdropStyle") }
    }
    var scrubberStyle: ScrubberStyle = .expandingPill {
        didSet { UserDefaults.standard.set(scrubberStyle.rawValue, forKey: "auric.scrubberStyle") }
    }
    var visualizerStyle: VisualizerStyle = .off {
        didSet { UserDefaults.standard.set(visualizerStyle.rawValue, forKey: "auric.visualizerStyle") }
    }
    var libraryDensity: LibraryDensity = .comfortable {
        didSet { UserDefaults.standard.set(libraryDensity.rawValue, forKey: "auric.libraryDensity") }
    }
    var albumGridColumns: AlbumGridColumns = .two {
        didSet { UserDefaults.standard.set(albumGridColumns.rawValue, forKey: "auric.albumGridColumns") }
    }
    var miniPlayerStyle: MiniPlayerStyle = .floatingPill {
        didSet { UserDefaults.standard.set(miniPlayerStyle.rawValue, forKey: "auric.miniPlayerStyle") }
    }
    var lyricsAlignment: LyricsAlignment = .leading {
        didSet { UserDefaults.standard.set(lyricsAlignment.rawValue, forKey: "auric.lyricsAlignment") }
    }
    var blurInactiveLyrics: Bool = true {
        didSet { UserDefaults.standard.set(blurInactiveLyrics, forKey: "auric.blurInactiveLyrics") }
    }
    var enable3DTouchTilt: Bool = true {
        didSet { UserDefaults.standard.set(enable3DTouchTilt, forKey: "auric.enable3DTouchTilt") }
    }
    var showQualityBadgesInLists: Bool = true {
        didSet { UserDefaults.standard.set(showQualityBadgesInLists, forKey: "auric.showQualityBadgesInLists") }
    }
    var showTrackNumbersInLists: Bool = false {
        didSet { UserDefaults.standard.set(showTrackNumbersInLists, forKey: "auric.showTrackNumbersInLists") }
    }
    var hapticIntensity: HapticIntensity = .full {
        didSet { UserDefaults.standard.set(hapticIntensity.rawValue, forKey: "auric.hapticIntensity") }
    }
    var animatedArtworkEnabled: Bool = true {
        didSet { UserDefaults.standard.set(animatedArtworkEnabled, forKey: "auric.animatedArtwork") }
    }
    var animatedBackdropEnabled: Bool = false {
        didSet { UserDefaults.standard.set(animatedBackdropEnabled, forKey: "auric.animatedBackdrop") }
    }
    var wordSyncedLyricsEnabled: Bool = true {
        didSet { UserDefaults.standard.set(wordSyncedLyricsEnabled, forKey: "auric.wordSyncedLyrics") }
    }
    var lyricsTextSize: LyricsTextSize = .standard {
        didSet { UserDefaults.standard.set(lyricsTextSize.rawValue, forKey: "auric.lyricsTextSize") }
    }
    var onlineLookupsOptIn: Bool = true {
        didSet { UserDefaults.standard.set(onlineLookupsOptIn, forKey: "auric.onlineLookupsOptIn") }
    }
    var musicBrainzOptIn: Bool = true {
        didSet { UserDefaults.standard.set(musicBrainzOptIn, forKey: "auric.musicBrainzOptIn") }
    }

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

    var duplicateTrackGroups: [DuplicateTrackGroup] {
        var grouped: [String: [EffectiveTrack]] = [:]
        for track in tracks {
            let normTitle = Formatters.canonicalSortName(track.title).lowercased()
            let normArtist = Formatters.canonicalSortName(track.artist).lowercased()
            guard !normTitle.isEmpty else { continue }
            let key = "\(normArtist)::\(normTitle)"
            grouped[key, default: []].append(track)
        }
        return grouped.compactMap { key, list in
            guard list.count > 1, let first = list.first else { return nil }
            let sortedByQuality = list.sorted { a, b in
                if a.sampleRate != b.sampleRate { return a.sampleRate > b.sampleRate }
                if (a.bitDepth ?? 16) != (b.bitDepth ?? 16) { return (a.bitDepth ?? 16) > (b.bitDepth ?? 16) }
                return a.raw.fileSize > b.raw.fileSize
            }
            return DuplicateTrackGroup(
                id: key,
                title: first.title,
                artist: first.artist,
                tracks: sortedByQuality
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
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
        if let rawAccent = defaults.string(forKey: "auric.accentColor"),
           let accent = AppAccentColor(rawValue: rawAccent) {
            self.accentColor = accent
        }
        if let rawMotion = defaults.string(forKey: "auric.artworkMotionStyle"),
           let motion = ArtworkMotionStyle(rawValue: rawMotion) {
            self.artworkMotionStyle = motion
        }
        if let rawCorner = defaults.string(forKey: "auric.artworkCornerStyle"),
           let corner = ArtworkCornerStyle(rawValue: rawCorner) {
            self.artworkCornerStyle = corner
        }
        if let rawLayout = defaults.string(forKey: "auric.nowPlayingLayout"),
           let layout = NowPlayingLayoutStyle(rawValue: rawLayout) {
            self.nowPlayingLayout = layout
        }
        if let rawBackdrop = defaults.string(forKey: "auric.backdropStyle"),
           let backdrop = NowPlayingBackdropStyle(rawValue: rawBackdrop) {
            self.backdropStyle = backdrop
        }
        if let rawScrubber = defaults.string(forKey: "auric.scrubberStyle"),
           let scrubber = ScrubberStyle(rawValue: rawScrubber) {
            self.scrubberStyle = scrubber
        }
        if let rawVis = defaults.string(forKey: "auric.visualizerStyle"),
           let vis = VisualizerStyle(rawValue: rawVis) {
            self.visualizerStyle = vis
        }
        if let rawDensity = defaults.string(forKey: "auric.libraryDensity"),
           let density = LibraryDensity(rawValue: rawDensity) {
            self.libraryDensity = density
        }
        let savedCols = defaults.integer(forKey: "auric.albumGridColumns")
        if let cols = AlbumGridColumns(rawValue: savedCols) {
            self.albumGridColumns = cols
        }
        if let rawMini = defaults.string(forKey: "auric.miniPlayerStyle"),
           let mini = MiniPlayerStyle(rawValue: rawMini) {
            self.miniPlayerStyle = mini
        }
        if let rawAlign = defaults.string(forKey: "auric.lyricsAlignment"),
           let align = LyricsAlignment(rawValue: rawAlign) {
            self.lyricsAlignment = align
        }
        if defaults.object(forKey: "auric.blurInactiveLyrics") != nil {
            self.blurInactiveLyrics = defaults.bool(forKey: "auric.blurInactiveLyrics")
        }
        if defaults.object(forKey: "auric.enable3DTouchTilt") != nil {
            self.enable3DTouchTilt = defaults.bool(forKey: "auric.enable3DTouchTilt")
        }
        if defaults.object(forKey: "auric.showQualityBadgesInLists") != nil {
            self.showQualityBadgesInLists = defaults.bool(forKey: "auric.showQualityBadgesInLists")
        }
        if defaults.object(forKey: "auric.showTrackNumbersInLists") != nil {
            self.showTrackNumbersInLists = defaults.bool(forKey: "auric.showTrackNumbersInLists")
        }
        if let rawHaptic = defaults.string(forKey: "auric.hapticIntensity"),
           let haptic = HapticIntensity(rawValue: rawHaptic) {
            self.hapticIntensity = haptic
        }
        if defaults.object(forKey: "auric.animatedArtwork") != nil {
            self.animatedArtworkEnabled = defaults.bool(forKey: "auric.animatedArtwork")
        }
        self.animatedBackdropEnabled = defaults.bool(forKey: "auric.animatedBackdrop")
        if defaults.object(forKey: "auric.wordSyncedLyrics") != nil {
            self.wordSyncedLyricsEnabled = defaults.bool(forKey: "auric.wordSyncedLyrics")
        }
        if let rawSize = defaults.string(forKey: "auric.lyricsTextSize"),
           let parsedSize = LyricsTextSize(rawValue: rawSize) {
            self.lyricsTextSize = parsedSize
        }
        if defaults.object(forKey: "auric.onlineLookupsOptIn") != nil {
            self.onlineLookupsOptIn = defaults.bool(forKey: "auric.onlineLookupsOptIn")
        } else {
            self.onlineLookupsOptIn = true
        }
        if defaults.object(forKey: "auric.musicBrainzOptIn") != nil {
            self.musicBrainzOptIn = defaults.bool(forKey: "auric.musicBrainzOptIn")
        } else {
            self.musicBrainzOptIn = true
        }
        self.recentSearches = defaults.stringArray(forKey: "auric.recentSearches") ?? []
        if defaults.object(forKey: "auric.preferLocalSidecarLyrics") != nil {
            self.preferLocalSidecarLyrics = defaults.bool(forKey: "auric.preferLocalSidecarLyrics")
        }
        if let savedLyricsData = defaults.data(forKey: "auric.lyricsProviders.v1"),
           let decodedLyrics = try? JSONDecoder().decode([LyricsProviderConfigItem].self, from: savedLyricsData),
           !decodedLyrics.isEmpty {
            self.lyricsProviders = decodedLyrics
        }
        if let savedMetaData = defaults.data(forKey: "auric.metadataProviders.v1"),
           let decodedMeta = try? JSONDecoder().decode([MetadataProviderConfigItem].self, from: savedMetaData),
           !decodedMeta.isEmpty {
            self.metadataProviders = decodedMeta
        }

        self.audioEngine.onResolveTrackURL = { [weak bookmarkManager] trackRecord in
            bookmarkManager?.resolveTrackURL(for: trackRecord)
        }
        self.audioEngine.onTrackFinishedListening = { [weak self] trackId, seconds, bitPerfect in
            guard let self else { return }
            try? self.database.recordPlayback(trackId: trackId, listenedSeconds: seconds, wasBitPerfect: bitPerfect)
            self.tracks = (try? self.database.fetchAllEffectiveTracks()) ?? self.tracks
            self.listeningStats = (try? self.database.fetchListeningStats()) ?? self.listeningStats
            self.playlists = (try? self.database.fetchPlaylistsWithTracks()) ?? self.playlists
        }
        self.audioEngine.onTrackChanged = { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadLyricsForCurrentTrack()
            }
        }

        bootstrap()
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
        listeningStats = (try? database.fetchListeningStats()) ?? ListeningStatsSummary()
    }

    func loadLyricsForCurrentTrack() async {
        guard let track = audioEngine.currentTrack else {
            currentLyrics = nil
            lastLyricsWaterfallTrace = []
            return
        }
        let resolvedURL = bookmarkManager.resolveTrackURL(for: track.raw)
        let result = await DefaultLyricsManager.shared.resolveLyricsWithWaterfall(
            for: track,
            fileURL: resolvedURL,
            allowOnline: onlineLookupsOptIn,
            orderedProviders: lyricsProviders,
            preferLocalSidecarFirst: preferLocalSidecarLyrics
        )
        currentLyrics = result.document
        lastLyricsWaterfallTrace = result.trace
    }

    func addExternalFolderAndScan(url: URL) {
        do {
            _ = try bookmarkManager.addExternalFolder(url: url)
            reloadFromDatabase()
            rescanAllFolders()
        } catch {
            AppLogger.library.error("Failed to add external folder: \(error.localizedDescription, privacy: .public)")
        }
    }

    func removeFolder(id: Int64) {
        do {
            try bookmarkManager.removeFolder(id: id)
            reloadFromDatabase()
        } catch {
            AppLogger.library.error("Failed to remove folder: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Re-creates the standard Files app directory structure (Music, Hi-Res, Albums, Playlists, Lyrics) and triggers a rescan.
    func recreateFilesAppHierarchy() {
        if let docsURL = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true) {
            bookmarkManager.createDefaultDocumentsHierarchy(at: docsURL)
            rescanAllFolders()
        }
    }

    func rescanAllFolders() {
        let currentFolders = bookmarkManager.fetchFolders()
        var resolvedPairs: [(folder: LibraryFolderRecord, url: URL)] = []
        for folder in currentFolders {
            if let resolvedURL = bookmarkManager.resolveFolderURL(for: folder) {
                resolvedPairs.append((folder: folder, url: resolvedURL))
            }
        }
        folders = bookmarkManager.fetchFolders()

        Task {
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
    }

    func rebuildAlbumArtistIndexes() {
        try? database.rebuildAlbumsAndArtists()
        reloadFromDatabase()
    }

    func removeTrackFromCatalog(trackId: Int64) {
        try? database.deleteTrackRecord(trackId: trackId)
        reloadFromDatabase()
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

    // MARK: - Standard & Smart Playlists + M3U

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

    func handleIncomingFileURL(_ url: URL) {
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
            let destURL = importedDir.appendingPathComponent(url.lastPathComponent)
            if !FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.copyItem(at: url, to: destURL)
            }
            rescanAllFolders()
        } catch {
            AppLogger.app.error("Failed to import opened file \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Online Metadata Application

    func applyOnlineMetadata(track: EffectiveTrack, candidate: MusicBrainzLookupCandidate) async {
        guard let trackId = track.raw.id else { return }
        var overrideRecord = (try? database.fetchMetadataOverride(trackId: trackId))
            ?? MetadataOverrideRecord(trackId: trackId, updatedAt: Date())
        overrideRecord.title = candidate.title
        overrideRecord.artist = candidate.artist
        overrideRecord.album = candidate.album
        if let yr = candidate.year {
            overrideRecord.year = yr
        }

        if let direct = candidate.directArtworkURL,
           let artUrl = URL(string: direct),
           let (data, _) = try? await URLSession.shared.data(from: artUrl),
           let key = await ArtworkCache.shared.storeArtworkData(data) {
            overrideRecord.customArtworkKey = key
        }
        saveMetadataOverride(overrideRecord)
    }

    // MARK: - Customisation Reset & JSON Backup / Restore

    func resetAllCustomisationsToDefault() {
        appearanceMode = .system
        accentColor = .crimson
        artworkMotionStyle = .livingVinyl
        artworkCornerStyle = .standard
        nowPlayingLayout = .classicStudio
        backdropStyle = .fluidMesh
        scrubberStyle = .expandingPill
        visualizerStyle = .off
        libraryDensity = .comfortable
        albumGridColumns = .two
        miniPlayerStyle = .floatingPill
        lyricsAlignment = .leading
        blurInactiveLyrics = true
        enable3DTouchTilt = true
        showQualityBadgesInLists = true
        showTrackNumbersInLists = false
        hapticIntensity = .full
        lyricsTextSize = .standard
        wordSyncedLyricsEnabled = true
    }

    func exportBackupJSON() -> String {
        let payload = AuricBackupPayload(
            appearanceMode: appearanceMode.rawValue,
            accentColor: accentColor.rawValue,
            artworkMotionStyle: artworkMotionStyle.rawValue,
            artworkCornerStyle: artworkCornerStyle.rawValue,
            nowPlayingLayout: nowPlayingLayout.rawValue,
            backdropStyle: backdropStyle.rawValue,
            scrubberStyle: scrubberStyle.rawValue,
            visualizerStyle: visualizerStyle.rawValue,
            libraryDensity: libraryDensity.rawValue,
            albumGridColumns: albumGridColumns.rawValue,
            miniPlayerStyle: miniPlayerStyle.rawValue,
            lyricsAlignment: lyricsAlignment.rawValue,
            lyricsTextSize: lyricsTextSize.rawValue,
            blurInactiveLyrics: blurInactiveLyrics,
            wordSyncedLyricsEnabled: wordSyncedLyricsEnabled,
            enable3DTouchTilt: enable3DTouchTilt,
            showQualityBadgesInLists: showQualityBadgesInLists,
            showTrackNumbersInLists: showTrackNumbersInLists,
            hapticIntensity: hapticIntensity.rawValue,
            bitPerfectMode: audioEngine.bitPerfectMode,
            eqEnabled: audioEngine.eqEnabled,
            eqPreset: audioEngine.eqPreset.rawValue,
            customEQGainsDb: audioEngine.customEQGainsDb,
            preampGainDb: audioEngine.preampGainDb,
            crossfadeEnabled: audioEngine.crossfadeEnabled,
            crossfadeSeconds: audioEngine.crossfadeSeconds,
            lyricsProviders: lyricsProviders,
            metadataProviders: metadataProviders
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload),
              let jsonString = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return jsonString
    }

    func importBackupJSON(from url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(AuricBackupPayload.self, from: data) else { return }

        if let m = AppAppearanceMode(rawValue: payload.appearanceMode) { appearanceMode = m }
        if let a = AppAccentColor(rawValue: payload.accentColor) { accentColor = a }
        if let ms = ArtworkMotionStyle(rawValue: payload.artworkMotionStyle) { artworkMotionStyle = ms }
        if let cs = ArtworkCornerStyle(rawValue: payload.artworkCornerStyle) { artworkCornerStyle = cs }
        if let nl = NowPlayingLayoutStyle(rawValue: payload.nowPlayingLayout) { nowPlayingLayout = nl }
        if let bs = NowPlayingBackdropStyle(rawValue: payload.backdropStyle) { backdropStyle = bs }
        if let ss = ScrubberStyle(rawValue: payload.scrubberStyle) { scrubberStyle = ss }
        if let vs = VisualizerStyle(rawValue: payload.visualizerStyle) { visualizerStyle = vs }
        if let ld = LibraryDensity(rawValue: payload.libraryDensity) { libraryDensity = ld }
        if let gc = AlbumGridColumns(rawValue: payload.albumGridColumns) { albumGridColumns = gc }
        if let mp = MiniPlayerStyle(rawValue: payload.miniPlayerStyle) { miniPlayerStyle = mp }
        if let la = LyricsAlignment(rawValue: payload.lyricsAlignment) { lyricsAlignment = la }
        if let ls = LyricsTextSize(rawValue: payload.lyricsTextSize) { lyricsTextSize = ls }
        blurInactiveLyrics = payload.blurInactiveLyrics
        wordSyncedLyricsEnabled = payload.wordSyncedLyricsEnabled
        enable3DTouchTilt = payload.enable3DTouchTilt
        showQualityBadgesInLists = payload.showQualityBadgesInLists
        showTrackNumbersInLists = payload.showTrackNumbersInLists
        if let hi = HapticIntensity(rawValue: payload.hapticIntensity) { hapticIntensity = hi }

        audioEngine.bitPerfectMode = payload.bitPerfectMode
        audioEngine.eqEnabled = payload.eqEnabled
        if payload.customEQGainsDb.count == 6 {
            audioEngine.customEQGainsDb = payload.customEQGainsDb
        }
        if let ep = EQPreset(rawValue: payload.eqPreset) {
            audioEngine.eqPreset = ep
        }
        audioEngine.preampGainDb = payload.preampGainDb
        audioEngine.crossfadeEnabled = payload.crossfadeEnabled
        audioEngine.crossfadeSeconds = payload.crossfadeSeconds
        if let lp = payload.lyricsProviders, !lp.isEmpty {
            lyricsProviders = lp
        }
        if let mp = payload.metadataProviders, !mp.isEmpty {
            metadataProviders = mp
        }
    }

    // MARK: - Provider Priority Reordering & Toggle Helpers

    func toggleLyricsProvider(id: String) {
        guard let idx = lyricsProviders.firstIndex(where: { $0.id == id }) else { return }
        let currentlyEnabledCount = lyricsProviders.filter { $0.isEnabled }.count
        if lyricsProviders[idx].isEnabled && currentlyEnabledCount <= 1 {
            return
        }
        lyricsProviders[idx].isEnabled.toggle()
        Task { await loadLyricsForCurrentTrack() }
    }

    func moveLyricsProvider(id: String, direction: Int) {
        let enabledIds = lyricsProviders.filter { $0.isEnabled }.map { $0.id }
        guard let currentEnabledPos = enabledIds.firstIndex(of: id) else { return }
        let targetEnabledPos = currentEnabledPos + direction
        guard targetEnabledPos >= 0 && targetEnabledPos < enabledIds.count else { return }
        let swapTargetId = enabledIds[targetEnabledPos]
        guard let i = lyricsProviders.firstIndex(where: { $0.id == id }),
              let j = lyricsProviders.firstIndex(where: { $0.id == swapTargetId }) else { return }
        lyricsProviders.swapAt(i, j)
        Task { await loadLyricsForCurrentTrack() }
    }

    func moveLyricsProviderToTop(id: String) {
        guard let idx = lyricsProviders.firstIndex(where: { $0.id == id }) else { return }
        var item = lyricsProviders.remove(at: idx)
        item.isEnabled = true
        lyricsProviders.insert(item, at: 0)
        Task { await loadLyricsForCurrentTrack() }
    }

    func resetLyricsProvidersToDefault() {
        lyricsProviders = LyricsProviderConfigItem.defaultProviders
        Task { await loadLyricsForCurrentTrack() }
    }

    func toggleMetadataProvider(id: String) {
        guard let idx = metadataProviders.firstIndex(where: { $0.id == id }) else { return }
        let enabledCount = metadataProviders.filter { $0.isEnabled }.count
        if metadataProviders[idx].isEnabled && enabledCount <= 1 {
            return
        }
        metadataProviders[idx].isEnabled.toggle()
    }

    func moveMetadataProvider(id: String, direction: Int) {
        guard let idx = metadataProviders.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < metadataProviders.count else { return }
        metadataProviders.swapAt(idx, target)
    }

    func moveMetadataProviderToTop(id: String) {
        guard let idx = metadataProviders.firstIndex(where: { $0.id == id }) else { return }
        let item = metadataProviders.remove(at: idx)
        metadataProviders.insert(item, at: 0)
    }

    func resetMetadataProvidersToDefault() {
        metadataProviders = MetadataProviderConfigItem.defaultProviders
    }
}
