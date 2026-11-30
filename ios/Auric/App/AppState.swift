import Foundation
import Observation
import SwiftUI

struct AuricToast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let systemImage: String
    let isError: Bool
    let undoTitle: String?
    let undoAction: (@MainActor () -> Void)?

    init(
        message: String,
        systemImage: String,
        isError: Bool = false,
        undoTitle: String? = nil,
        undoAction: (@MainActor () -> Void)? = nil
    ) {
        self.message = message
        self.systemImage = systemImage
        self.isError = isError
        self.undoTitle = undoTitle
        self.undoAction = undoAction
    }

    static func == (lhs: AuricToast, rhs: AuricToast) -> Bool {
        lhs.id == rhs.id && lhs.message == rhs.message && lhs.isError == rhs.isError
    }
}

enum HomeScreenSection: String, CaseIterable, Identifiable, Codable, Sendable {
    case recentlyPlayed = "recentlyPlayed"
    case recentlyAdded = "recentlyAdded"
    case fromYourLibrary = "fromYourLibrary"
    case quickPlay = "quickPlay"
    case playlists = "playlists"
    case albums = "albums"
    case artists = "artists"
    case favorites = "favorites"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recentlyPlayed: return "Recently Played"
        case .recentlyAdded: return "Recently Added"
        case .fromYourLibrary: return "From Your Library"
        case .quickPlay: return "Quick Play"
        case .playlists: return "Playlists"
        case .albums: return "Albums"
        case .artists: return "Artists"
        case .favorites: return "Favorite Songs"
        }
    }

    var subtitle: String {
        switch self {
        case .recentlyPlayed: return "Albums and songs you listened to recently"
        case .recentlyAdded: return "Newest music added to your device"
        case .fromYourLibrary: return "Personal mixes crafted from your collection"
        case .quickPlay: return "One-tap shuffle, lossless, and unplayed mixes"
        case .playlists: return "Your personal and smart playlists"
        case .albums: return "Featured albums from your library"
        case .artists: return "Circular artist portraits from your library"
        case .favorites: return "Quick access to your starred songs"
        }
    }

    var systemImage: String {
        switch self {
        case .recentlyPlayed: return "clock.arrow.circlepath"
        case .recentlyAdded: return "sparkles.rectangle.stack"
        case .fromYourLibrary: return "rectangle.portrait.on.rectangle.portrait.angled.fill"
        case .quickPlay: return "play.square.stack.fill"
        case .playlists: return "music.note.list"
        case .albums: return "square.stack.fill"
        case .artists: return "music.mic"
        case .favorites: return "star.fill"
        }
    }

    static let defaultOrder: [HomeScreenSection] = [
        .recentlyPlayed,
        .fromYourLibrary,
        .quickPlay,
        .recentlyAdded,
        .playlists,
        .albums,
        .artists,
        .favorites
    ]
}

enum LibrarySection: String, CaseIterable, Identifiable, Codable, Sendable {
    case playlists = "playlists"
    case artists = "artists"
    case albums = "albums"
    case songs = "songs"
    case favorites = "favorites"
    case genres = "genres"
    case folders = "folders"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .playlists: return "Playlists"
        case .artists: return "Artists"
        case .albums: return "Albums"
        case .songs: return "Songs"
        case .favorites: return "Favorites"
        case .genres: return "Genres"
        case .folders: return "Folders"
        }
    }

    var systemImage: String {
        switch self {
        case .playlists: return "music.note.list"
        case .artists: return "music.mic"
        case .albums: return "square.stack"
        case .songs: return "music.note"
        case .favorites: return "star"
        case .genres: return "guitars"
        case .folders: return "folder"
        }
    }

    static let defaultOrder: [LibrarySection] = [
        .playlists,
        .artists,
        .albums,
        .songs,
        .favorites,
        .genres,
        .folders
    ]
}

// MARK: - Now Playing Cover Style

enum NowPlayingCoverStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case immersiveHero = "immersiveHero"
    case floatingCard = "floatingCard"
    case compactFramed = "compactFramed"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .immersiveHero: return "Immersive Full-Bleed"
        case .floatingCard: return "Floating Studio Card"
        case .compactFramed: return "Minimal Framed"
        }
    }

    var subtitle: String {
        switch self {
        case .immersiveHero:
            return "Apple Music edge-to-edge hero artwork with progressive optical blur"
        case .floatingCard:
            return "Classic floating square album cover with dynamic playback shadow"
        case .compactFramed:
            return "Centered glass-framed cover with extra breathing room for controls"
        }
    }

    var systemImage: String {
        switch self {
        case .immersiveHero: return "rectangle.portrait.topthird.inset.filled"
        case .floatingCard: return "square.fill"
        case .compactFramed: return "square.inset.filled"
        }
    }
}

// MARK: - Sorting Models Across Songs, Albums, Artists & Playlists

enum ArtistSortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case name = "Artist Name"
    case trackCount = "Number of Songs"
    case dateAdded = "Recently Added"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .name: return true
        case .trackCount, .dateAdded: return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .name:
            return ascending ? "A–Z" : "Z–A"
        case .trackCount:
            return ascending ? "Fewest Songs" : "Most Songs"
        case .dateAdded:
            return ascending ? "Oldest First" : "Newest First"
        }
    }
}

enum PlaylistListSortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case customOrder = "Custom Order"
    case name = "Playlist Name"
    case dateCreated = "Date Created"
    case recentlyUpdated = "Recently Updated"
    case trackCount = "Number of Songs"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .customOrder, .name: return true
        case .dateCreated, .recentlyUpdated, .trackCount: return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .customOrder:
            return ascending ? "Manual Order" : "Reverse Manual"
        case .name:
            return ascending ? "A–Z" : "Z–A"
        case .dateCreated, .recentlyUpdated:
            return ascending ? "Oldest First" : "Newest First"
        case .trackCount:
            return ascending ? "Fewest Songs" : "Most Songs"
        }
    }
}

enum PlaylistTrackSortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case customOrder = "Custom Order"
    case title = "Title"
    case artist = "Artist"
    case album = "Album"
    case duration = "Duration"
    case dateAdded = "Date Added"
    case trackNumber = "Track Number"
    case year = "Release Year"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .customOrder, .title, .artist, .album, .trackNumber:
            return true
        case .duration, .dateAdded, .year:
            return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .customOrder:
            return ascending ? "Manual Order" : "Reverse Manual"
        case .title, .artist, .album:
            return ascending ? "A–Z" : "Z–A"
        case .duration:
            return ascending ? "Shortest First" : "Longest First"
        case .dateAdded, .year:
            return ascending ? "Oldest First" : "Newest First"
        case .trackNumber:
            return ascending ? "1 → 99" : "99 → 1"
        }
    }
}

struct PlaylistSortPreference: Codable, Equatable, Sendable {
    var order: PlaylistTrackSortOrder = .customOrder
    var ascending: Bool = true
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

    // MARK: - Essential User Preferences & Layout Customization

    var appearanceMode: AppAppearanceMode = .system {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "auric.appearanceMode") }
    }

    var hapticsEnabled: Bool = true {
        didSet { Haptics.isEnabled = hapticsEnabled }
    }

    var nowPlayingCoverStyle: NowPlayingCoverStyle = .immersiveHero {
        didSet { UserDefaults.standard.set(nowPlayingCoverStyle.rawValue, forKey: "auric.nowPlayingCoverStyle") }
    }

    var animatedArtworkEnabled: Bool = true {
        didSet { UserDefaults.standard.set(animatedArtworkEnabled, forKey: "auric.animatedArtworkEnabled") }
    }

    var showQualityBadgeInNowPlaying: Bool = true {
        didSet { UserDefaults.standard.set(showQualityBadgeInNowPlaying, forKey: "auric.showQualityBadgeInNowPlaying") }
    }

    var showTrackQualityInLists: Bool = false {
        didSet { UserDefaults.standard.set(showTrackQualityInLists, forKey: "auric.showTrackQualityInLists") }
    }

    var showRecentlyAddedInLibrary: Bool = true {
        didSet { UserDefaults.standard.set(showRecentlyAddedInLibrary, forKey: "auric.showRecentlyAddedInLibrary") }
    }

    var defaultTrackSortOrder: TrackSortOrder = .title {
        didSet { UserDefaults.standard.set(defaultTrackSortOrder.rawValue, forKey: "auric.defaultTrackSortOrder") }
    }

    var defaultTrackSortAscending: Bool = true {
        didSet { UserDefaults.standard.set(defaultTrackSortAscending, forKey: "auric.defaultTrackSortAscending") }
    }

    var defaultAlbumSortOrder: AlbumSortOrder = .dateAdded {
        didSet { UserDefaults.standard.set(defaultAlbumSortOrder.rawValue, forKey: "auric.defaultAlbumSortOrder") }
    }

    var defaultAlbumSortAscending: Bool = false {
        didSet { UserDefaults.standard.set(defaultAlbumSortAscending, forKey: "auric.defaultAlbumSortAscending") }
    }

    var defaultArtistSortOrder: ArtistSortOrder = .name {
        didSet { UserDefaults.standard.set(defaultArtistSortOrder.rawValue, forKey: "auric.defaultArtistSortOrder") }
    }

    var defaultArtistSortAscending: Bool = true {
        didSet { UserDefaults.standard.set(defaultArtistSortAscending, forKey: "auric.defaultArtistSortAscending") }
    }

    var defaultPlaylistListSortOrder: PlaylistListSortOrder = .customOrder {
        didSet { UserDefaults.standard.set(defaultPlaylistListSortOrder.rawValue, forKey: "auric.defaultPlaylistListSortOrder") }
    }

    var defaultPlaylistListSortAscending: Bool = true {
        didSet { UserDefaults.standard.set(defaultPlaylistListSortAscending, forKey: "auric.defaultPlaylistListSortAscending") }
    }

    var favoriteTrackSortOrder: TrackSortOrder = .dateAdded {
        didSet { UserDefaults.standard.set(favoriteTrackSortOrder.rawValue, forKey: "auric.favoriteTrackSortOrder") }
    }

    var favoriteTrackSortAscending: Bool = false {
        didSet { UserDefaults.standard.set(favoriteTrackSortAscending, forKey: "auric.favoriteTrackSortAscending") }
    }

    var playlistSortPreferences: [String: PlaylistSortPreference] = [:] {
        didSet {
            if let data = try? JSONEncoder().encode(playlistSortPreferences) {
                UserDefaults.standard.set(data, forKey: "auric.playlistSortPreferences")
            }
        }
    }

    func sortPreference(forPlaylistId playlistId: Int64) -> PlaylistSortPreference {
        playlistSortPreferences[String(playlistId)] ?? PlaylistSortPreference()
    }

    func setSortPreference(_ pref: PlaylistSortPreference, forPlaylistId playlistId: Int64) {
        playlistSortPreferences[String(playlistId)] = pref
    }

    var orderedHomeSections: [HomeScreenSection] = HomeScreenSection.defaultOrder {
        didSet {
            UserDefaults.standard.set(orderedHomeSections.map(\.rawValue), forKey: "auric.orderedHomeSections")
        }
    }

    var hiddenHomeSections: Set<HomeScreenSection> = [] {
        didSet {
            UserDefaults.standard.set(hiddenHomeSections.map(\.rawValue), forKey: "auric.hiddenHomeSections")
        }
    }

    var orderedLibrarySections: [LibrarySection] = LibrarySection.defaultOrder {
        didSet {
            UserDefaults.standard.set(orderedLibrarySections.map(\.rawValue), forKey: "auric.orderedLibrarySections")
        }
    }

    var hiddenLibrarySections: Set<LibrarySection> = [] {
        didSet {
            UserDefaults.standard.set(hiddenLibrarySections.map(\.rawValue), forKey: "auric.hiddenLibrarySections")
        }
    }

    var visibleHomeSections: [HomeScreenSection] {
        orderedHomeSections.filter { !hiddenHomeSections.contains($0) }
    }

    var visibleLibrarySections: [LibrarySection] {
        orderedLibrarySections.filter { !hiddenLibrarySections.contains($0) }
    }

    func isHomeSectionEnabled(_ section: HomeScreenSection) -> Bool {
        !hiddenHomeSections.contains(section)
    }

    func setHomeSection(_ section: HomeScreenSection, enabled: Bool) {
        if enabled {
            hiddenHomeSections.remove(section)
        } else {
            hiddenHomeSections.insert(section)
        }
    }

    func moveHomeSections(from source: IndexSet, to destination: Int) {
        var updated = orderedHomeSections
        let moving = source.map { updated[$0] }
        for idx in source.sorted(by: >) {
            updated.remove(at: idx)
        }
        let target = min(updated.count, max(0, destination - source.filter { $0 < destination }.count))
        updated.insert(contentsOf: moving, at: target)
        orderedHomeSections = updated
    }

    func resetHomeSectionsToDefault() {
        orderedHomeSections = HomeScreenSection.defaultOrder
        hiddenHomeSections = []
    }

    func isLibrarySectionEnabled(_ section: LibrarySection) -> Bool {
        !hiddenLibrarySections.contains(section)
    }

    func setLibrarySection(_ section: LibrarySection, enabled: Bool) {
        if enabled {
            hiddenLibrarySections.remove(section)
        } else {
            hiddenLibrarySections.insert(section)
        }
    }

    func moveLibrarySections(from source: IndexSet, to destination: Int) {
        var updated = orderedLibrarySections
        let moving = source.map { updated[$0] }
        for idx in source.sorted(by: >) {
            updated.remove(at: idx)
        }
        let target = min(updated.count, max(0, destination - source.filter { $0 < destination }.count))
        updated.insert(contentsOf: moving, at: target)
        orderedLibrarySections = updated
    }

    func resetLibrarySectionsToDefault() {
        orderedLibrarySections = LibrarySection.defaultOrder
        hiddenLibrarySections = []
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
        if defaults.object(forKey: Haptics.userDefaultsKey) != nil {
            self.hapticsEnabled = defaults.bool(forKey: Haptics.userDefaultsKey)
        }
        if let rawCoverStyle = defaults.string(forKey: "auric.nowPlayingCoverStyle"),
           let coverStyle = NowPlayingCoverStyle(rawValue: rawCoverStyle) {
            self.nowPlayingCoverStyle = coverStyle
        }
        if defaults.object(forKey: "auric.animatedArtworkEnabled") != nil {
            self.animatedArtworkEnabled = defaults.bool(forKey: "auric.animatedArtworkEnabled")
        }
        if defaults.object(forKey: "auric.showQualityBadgeInNowPlaying") != nil {
            self.showQualityBadgeInNowPlaying = defaults.bool(forKey: "auric.showQualityBadgeInNowPlaying")
        }
        if defaults.object(forKey: "auric.showTrackQualityInLists") != nil {
            self.showTrackQualityInLists = defaults.bool(forKey: "auric.showTrackQualityInLists")
        }
        if defaults.object(forKey: "auric.showRecentlyAddedInLibrary") != nil {
            self.showRecentlyAddedInLibrary = defaults.bool(forKey: "auric.showRecentlyAddedInLibrary")
        }
        if let rawTrackSort = defaults.string(forKey: "auric.defaultTrackSortOrder"),
           let trackSort = TrackSortOrder(rawValue: rawTrackSort) {
            self.defaultTrackSortOrder = trackSort
        }
        if defaults.object(forKey: "auric.defaultTrackSortAscending") != nil {
            self.defaultTrackSortAscending = defaults.bool(forKey: "auric.defaultTrackSortAscending")
        }
        if let rawAlbumSort = defaults.string(forKey: "auric.defaultAlbumSortOrder"),
           let albumSort = AlbumSortOrder(rawValue: rawAlbumSort) {
            self.defaultAlbumSortOrder = albumSort
        }
        if defaults.object(forKey: "auric.defaultAlbumSortAscending") != nil {
            self.defaultAlbumSortAscending = defaults.bool(forKey: "auric.defaultAlbumSortAscending")
        }
        if let rawArtistSort = defaults.string(forKey: "auric.defaultArtistSortOrder"),
           let artistSort = ArtistSortOrder(rawValue: rawArtistSort) {
            self.defaultArtistSortOrder = artistSort
        }
        if defaults.object(forKey: "auric.defaultArtistSortAscending") != nil {
            self.defaultArtistSortAscending = defaults.bool(forKey: "auric.defaultArtistSortAscending")
        }
        if let rawPlSort = defaults.string(forKey: "auric.defaultPlaylistListSortOrder"),
           let plSort = PlaylistListSortOrder(rawValue: rawPlSort) {
            self.defaultPlaylistListSortOrder = plSort
        }
        if defaults.object(forKey: "auric.defaultPlaylistListSortAscending") != nil {
            self.defaultPlaylistListSortAscending = defaults.bool(forKey: "auric.defaultPlaylistListSortAscending")
        }
        if let rawFavSort = defaults.string(forKey: "auric.favoriteTrackSortOrder"),
           let favSort = TrackSortOrder(rawValue: rawFavSort) {
            self.favoriteTrackSortOrder = favSort
        }
        if defaults.object(forKey: "auric.favoriteTrackSortAscending") != nil {
            self.favoriteTrackSortAscending = defaults.bool(forKey: "auric.favoriteTrackSortAscending")
        }
        if let data = defaults.data(forKey: "auric.playlistSortPreferences"),
           let decoded = try? JSONDecoder().decode([String: PlaylistSortPreference].self, from: data) {
            self.playlistSortPreferences = decoded
        }
        if let rawHomeOrder = defaults.stringArray(forKey: "auric.orderedHomeSections") {
            var decoded = rawHomeOrder.compactMap(HomeScreenSection.init(rawValue:))
            for section in HomeScreenSection.defaultOrder where !decoded.contains(section) {
                decoded.append(section)
            }
            if !decoded.isEmpty {
                self.orderedHomeSections = decoded
            }
        }
        if let rawHomeHidden = defaults.stringArray(forKey: "auric.hiddenHomeSections") {
            self.hiddenHomeSections = Set(rawHomeHidden.compactMap(HomeScreenSection.init(rawValue:)))
        }
        if let rawLibOrder = defaults.stringArray(forKey: "auric.orderedLibrarySections") {
            var decoded = rawLibOrder.compactMap(LibrarySection.init(rawValue:))
            for section in LibrarySection.defaultOrder where !decoded.contains(section) {
                decoded.append(section)
            }
            if !decoded.isEmpty {
                self.orderedLibrarySections = decoded
            }
        }
        if let rawLibHidden = defaults.stringArray(forKey: "auric.hiddenLibrarySections") {
            self.hiddenLibrarySections = Set(rawLibHidden.compactMap(LibrarySection.init(rawValue:)))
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

    func showToast(
        _ message: String,
        systemImage: String,
        isError: Bool = false,
        undoTitle: String? = nil,
        undoAction: (@MainActor () -> Void)? = nil
    ) {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            activeToast = AuricToast(
                message: message,
                systemImage: systemImage,
                isError: isError,
                undoTitle: undoTitle,
                undoAction: undoAction
            )
        }
        let durationNs: UInt64 = (isError || undoAction != nil) ? 3_800_000_000 : 2_200_000_000
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: durationNs)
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
            Haptics.success()
            showToast("Added \"\(folder.displayName)\"", systemImage: "folder.badge.plus")
            rescanAllFolders()
        } catch {
            AppLogger.library.error("Failed to add external folder: \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not access folder", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func removeFolder(id: Int64) {
        do {
            try bookmarkManager.removeFolder(id: id)
            reloadFromDatabase()
            Haptics.selection()
            showToast("Folder Removed", systemImage: "folder.badge.minus")
        } catch {
            AppLogger.library.error("Failed to remove folder: \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not remove folder", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func cancelScan() {
        Task {
            await scanner.cancelCurrentScan()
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
                    if progress.updatedTracks > 0 {
                        self.showToast(
                            "Indexed \(progress.updatedTracks) \(progress.updatedTracks == 1 ? "Song" : "Songs")",
                            systemImage: "checkmark.circle.fill"
                        )
                    }
                    self.resolveMissingStaticArtworksInBackground()
                }
            }
        }
    }

    /// Background pass that resolves missing static album artwork via MusicBrainz + Cover Art Archive / iTunes
    /// when neither embedded tags nor local folder artwork were present.
    func resolveMissingStaticArtworksInBackground() {
        let albumsNeedingArt = albums.filter { ($0.artworkKey ?? "").isEmpty && $0.title != "Unknown Album" }
        guard !albumsNeedingArt.isEmpty else { return }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            var didResolveAny = false
            for album in albumsNeedingArt.prefix(15) {
                if Task.isCancelled { break }
                if let resolvedKey = await MusicBrainzService.shared.resolveMissingAlbumArtworkIfNeeded(
                    albumTitle: album.title,
                    artist: album.albumArtist,
                    trackTitle: nil
                ), !resolvedKey.isEmpty {
                    didResolveAny = true
                }
            }
            if didResolveAny {
                await MainActor.run { [weak self] in
                    self?.reloadFromDatabase()
                }
            }
        }
    }

    /// Manually relinks a missing/unavailable TrackRecord to a user-selected audio file URL while preserving its permanent track ID.
    func relinkMissingTrack(_ track: EffectiveTrack, toFileURL url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }

        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = Int64(values?.fileSize ?? 0)
        let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? Date().timeIntervalSince1970
        let contentHash = AudioFileHasher.computeContentHash(for: url, fileSize: fileSize)
        let bookmark = (try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil))
            ?? (try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil))

        var matchedFolderId: Int64? = nil
        var relativePath = url.lastPathComponent
        for folder in folders {
            if let rootURL = bookmarkManager.resolveFolderURL(for: folder) {
                let rootPath = rootURL.standardizedFileURL.path
                let fullPath = url.standardizedFileURL.path
                if fullPath.hasPrefix(rootPath) {
                    matchedFolderId = folder.id
                    var rel = String(fullPath.dropFirst(rootPath.count))
                    while rel.hasPrefix("/") { rel.removeFirst() }
                    relativePath = rel
                    break
                }
            }
        }

        do {
            try database.relinkTrack(
                trackId: track.id,
                toFileURL: url,
                folderId: matchedFolderId,
                relativePath: relativePath,
                fileSize: fileSize,
                modifiedAt: mtime,
                contentHash: contentHash,
                bookmarkData: bookmark
            )
            reloadFromDatabase()
            Haptics.success()
            showToast("Relinked \"\(track.title)\"", systemImage: "link.badge.plus")
        } catch {
            AppLogger.database.error("Failed to relink track \(track.id): \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not relink audio file", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    // MARK: - Favorites, Metadata Overrides & Library Removal

    func toggleFavorite(for track: EffectiveTrack) {
        guard let tid = track.raw.id else { return }
        do {
            let newFav = try database.toggleFavorite(trackId: tid)
            if let idx = tracks.firstIndex(where: { $0.id == tid }) {
                tracks[idx].isFavorite = newFav
            }
            if audioEngine.currentTrack?.id == tid {
                audioEngine.currentTrack?.isFavorite = newFav
            }
            for qIdx in audioEngine.queue.indices where audioEngine.queue[qIdx].id == tid {
                audioEngine.queue[qIdx].isFavorite = newFav
            }
            for hIdx in audioEngine.history.indices where audioEngine.history[hIdx].id == tid {
                audioEngine.history[hIdx].isFavorite = newFav
            }
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? playlists
            Haptics.lightImpact()
            showToast(
                newFav ? "Favorited" : "Removed from Favorites",
                systemImage: newFav ? "star.fill" : "star.slash"
            )
        } catch {
            Haptics.error()
            showToast("Could not update favorite", systemImage: "exclamationmark.triangle.fill", isError: true)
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
            for qIdx in audioEngine.queue.indices {
                let qId = audioEngine.queue[qIdx].id
                if let updated = tracks.first(where: { $0.id == qId }) {
                    audioEngine.queue[qIdx] = updated
                }
            }
            Haptics.success()
            showToast("Song Info Updated", systemImage: "checkmark.circle.fill")
        } catch {
            AppLogger.database.error("Failed to save metadata override: \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not save song info", systemImage: "exclamationmark.triangle.fill", isError: true)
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
            for qIdx in audioEngine.queue.indices {
                let qId = audioEngine.queue[qIdx].id
                if let updated = tracks.first(where: { $0.id == qId }) {
                    audioEngine.queue[qIdx] = updated
                }
            }
            Haptics.selection()
            showToast("Restored Original Tags", systemImage: "arrow.counterclockwise")
        } catch {
            AppLogger.database.error("Failed to reset metadata override: \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not reset song tags", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    /// Returns true if the track resides inside the app's own Documents directory ("On My iPhone › Auric") and can be deleted from disk.
    func isTrackStoredInAppDocuments(_ track: EffectiveTrack) -> Bool {
        if let folderId = track.raw.folderId,
           let folder = folders.first(where: { $0.id == folderId }) {
            return folder.isBuiltInDocuments
        }
        guard let docsURL = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false) else {
            return false
        }
        return track.raw.absolutePathBookmarkHint.hasPrefix(docsURL.path)
    }

    /// Removes a track from the Auric library database, and optionally deletes the local file if stored in On My iPhone › Auric.
    func removeTrackFromLibrary(_ track: EffectiveTrack, deleteLocalFileIfInAppDocuments: Bool) {
        let tid = track.id
        if deleteLocalFileIfInAppDocuments && isTrackStoredInAppDocuments(track) {
            if let resolvedURL = bookmarkManager.resolveTrackURL(for: track.raw),
               FileManager.default.fileExists(atPath: resolvedURL.path) {
                do {
                    try FileManager.default.removeItem(at: resolvedURL)
                } catch {
                    AppLogger.library.error("Failed to remove local file \(resolvedURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    Haptics.error()
                    showToast("Could not delete audio file", systemImage: "exclamationmark.triangle.fill", isError: true)
                    return
                }
            }
        }

        do {
            // Remove from active playback queue if present
            let queueOffsets = IndexSet(
                audioEngine.queue.enumerated().compactMap { idx, item in item.id == tid ? idx : nil }
            )
            if !queueOffsets.isEmpty {
                audioEngine.removeFromQueue(at: queueOffsets)
            }
            audioEngine.history.removeAll { $0.id == tid }

            try database.deleteTrackRecord(trackId: tid)
            reloadFromDatabase()
            Haptics.success()
            showToast("Removed from Library", systemImage: "trash")
        } catch {
            AppLogger.database.error("Failed to remove track from database: \(error.localizedDescription, privacy: .public)")
            Haptics.error()
            showToast("Could not remove song", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func clearListeningHistory() {
        do {
            try database.clearPlayHistory()
            audioEngine.history.removeAll()
            reloadFromDatabase()
            Haptics.success()
            showToast("Listening History Cleared", systemImage: "clock.badge.checkmark")
        } catch {
            Haptics.error()
            showToast("Could not clear history", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    // MARK: - Playlists

    @discardableResult
    func createPlaylist(
        name: String,
        details: String? = nil,
        customArtworkKey: String? = nil,
        initialTrackIds: [Int64] = []
    ) -> PlaylistRecord? {
        do {
            let record = try database.createPlaylist(
                name: name,
                details: details,
                customArtworkKey: customArtworkKey,
                initialTrackIds: initialTrackIds
            )
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.success()
            showToast("Created \"\(record.name)\"", systemImage: "music.note.list")
            return record
        } catch {
            Haptics.error()
            showToast("Could not create playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
            return nil
        }
    }

    func createSmartPlaylist(
        name: String,
        details: String? = nil,
        customArtworkKey: String? = nil,
        rules: SmartPlaylistRules
    ) {
        do {
            let record = try database.createSmartPlaylist(
                name: name,
                details: details,
                customArtworkKey: customArtworkKey,
                rules: rules
            )
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.success()
            showToast("Created \"\(record.name)\"", systemImage: "sparkles")
        } catch {
            Haptics.error()
            showToast("Could not create smart playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func updateSmartPlaylist(
        id: Int64,
        name: String,
        details: String? = nil,
        customArtworkKey: String? = nil,
        rules: SmartPlaylistRules
    ) {
        do {
            try database.updateSmartPlaylist(
                id: id,
                name: name,
                details: details,
                customArtworkKey: customArtworkKey,
                rules: rules
            )
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.success()
            showToast("Smart Playlist Updated", systemImage: "sparkles")
        } catch {
            Haptics.error()
            showToast("Could not update smart playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func updatePlaylist(id: Int64, name: String, details: String?, customArtworkKey: String? = nil) {
        do {
            try database.updatePlaylist(id: id, name: name, details: details, customArtworkKey: customArtworkKey)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.success()
            showToast("Playlist Updated", systemImage: "checkmark.circle.fill")
        } catch {
            Haptics.error()
            showToast("Could not update playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    @discardableResult
    func duplicatePlaylist(id: Int64, orderedTrackIds: [Int64]? = nil) -> PlaylistRecord? {
        guard let existing = playlists.first(where: { $0.id == id }) else { return nil }
        let copyName = existing.playlist.isSmart
            ? "\(existing.playlist.name) (Snapshot)"
            : "\(existing.playlist.name) Copy"
        let trackIds = orderedTrackIds ?? existing.tracks.map(\.id)
        return createPlaylist(
            name: copyName,
            details: existing.playlist.details,
            customArtworkKey: existing.playlist.customArtworkKey,
            initialTrackIds: trackIds
        )
    }

    func deletePlaylist(id: Int64) {
        let existing = playlists.first(where: { $0.id == id })
        do {
            try database.deletePlaylist(id: id)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.selection()
            if let existing {
                let savedRecord = existing.playlist
                let savedTrackIds = existing.tracks.map(\.id)
                showToast(
                    "Deleted \"\(savedRecord.name)\"",
                    systemImage: "trash",
                    undoTitle: "Undo"
                ) { [weak self] in
                    guard let self else { return }
                    if savedRecord.isSmart, let rules = existing.smartRules {
                        self.createSmartPlaylist(
                            name: savedRecord.name,
                            details: savedRecord.details,
                            customArtworkKey: savedRecord.customArtworkKey,
                            rules: rules
                        )
                    } else {
                        _ = self.createPlaylist(
                            name: savedRecord.name,
                            details: savedRecord.details,
                            customArtworkKey: savedRecord.customArtworkKey,
                            initialTrackIds: savedTrackIds
                        )
                    }
                }
            } else {
                showToast("Playlist Deleted", systemImage: "trash")
            }
        } catch {
            Haptics.error()
            showToast("Could not delete playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    @discardableResult
    func addTrack(_ trackId: Int64, toPlaylist playlistId: Int64, silentToast: Bool = false) -> Bool {
        do {
            let added = try database.addTrack(trackId, toPlaylist: playlistId)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            if !silentToast {
                let plName = playlists.first(where: { $0.id == playlistId })?.playlist.name ?? "Playlist"
                if added {
                    Haptics.success()
                    showToast("Added to \"\(plName)\"", systemImage: "text.badge.plus", undoTitle: "Undo") { [weak self] in
                        self?.removeTrack(trackId, fromPlaylist: playlistId)
                    }
                } else {
                    Haptics.selection()
                    showToast("Already in \"\(plName)\"", systemImage: "checkmark.circle")
                }
            }
            return added
        } catch {
            if !silentToast {
                Haptics.error()
                showToast("Could not add to playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
            }
            return false
        }
    }

    func addTrack(_ trackId: Int64, toPlaylists playlistIds: [Int64]) {
        guard !playlistIds.isEmpty else { return }
        if playlistIds.count == 1, let single = playlistIds.first {
            _ = addTrack(trackId, toPlaylist: single, silentToast: false)
            return
        }
        var addedPlaylistIds: [Int64] = []
        for pid in playlistIds {
            if (try? database.addTrack(trackId, toPlaylist: pid)) == true {
                addedPlaylistIds.append(pid)
            }
        }
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
        if addedPlaylistIds.isEmpty {
            Haptics.selection()
            showToast("Already in Selected Playlists", systemImage: "checkmark.circle")
        } else {
            Haptics.success()
            let count = addedPlaylistIds.count
            showToast(
                "Added to \(count) \(count == 1 ? "Playlist" : "Playlists")",
                systemImage: "text.badge.plus",
                undoTitle: "Undo"
            ) { [weak self] in
                guard let self else { return }
                for pid in addedPlaylistIds {
                    try? self.database.removeTrack(trackId, fromPlaylist: pid)
                }
                self.playlists = (try? self.database.fetchPlaylistsWithTracks()) ?? []
                self.showToast("Removed from Playlists", systemImage: "arrow.uturn.backward")
            }
        }
    }

    func addTracks(_ trackIds: [Int64], toPlaylist playlistId: Int64) {
        guard !trackIds.isEmpty else { return }
        if trackIds.count == 1, let single = trackIds.first {
            _ = addTrack(single, toPlaylist: playlistId, silentToast: false)
            return
        }
        var addedTrackIds: [Int64] = []
        for tid in trackIds {
            if (try? database.addTrack(tid, toPlaylist: playlistId)) == true {
                addedTrackIds.append(tid)
            }
        }
        playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
        let plName = playlists.first(where: { $0.id == playlistId })?.playlist.name ?? "Playlist"
        if addedTrackIds.isEmpty {
            Haptics.selection()
            showToast("Already in \"\(plName)\"", systemImage: "checkmark.circle")
        } else {
            Haptics.success()
            let count = addedTrackIds.count
            showToast(
                "Added \(count) \(count == 1 ? "Song" : "Songs") to \"\(plName)\"",
                systemImage: "text.badge.plus",
                undoTitle: "Undo"
            ) { [weak self] in
                guard let self else { return }
                for tid in addedTrackIds {
                    try? self.database.removeTrack(tid, fromPlaylist: playlistId)
                }
                self.playlists = (try? self.database.fetchPlaylistsWithTracks()) ?? []
                self.showToast("Removed from \"\(plName)\"", systemImage: "arrow.uturn.backward")
            }
        }
    }

    func reorderPlaylists(orderedPlaylistIds: [Int64]) {
        do {
            try database.updatePlaylistsOrder(orderedPlaylistIds: orderedPlaylistIds)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.selection()
            showToast("Playlist Order Updated", systemImage: "arrow.up.arrow.down")
        } catch {
            Haptics.error()
            showToast("Could not reorder playlists", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func removeTrack(_ trackId: Int64, fromPlaylist playlistId: Int64) {
        do {
            try database.removeTrack(trackId, fromPlaylist: playlistId)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            Haptics.selection()
            showToast("Removed from Playlist", systemImage: "minus.circle", undoTitle: "Undo") { [weak self] in
                _ = self?.addTrack(trackId, toPlaylist: playlistId, silentToast: true)
                self?.showToast("Restored to Playlist", systemImage: "arrow.uturn.backward")
            }
        } catch {
            Haptics.error()
            showToast("Could not remove from playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func replacePlaylistTracks(playlistId: Int64, orderedTrackIds: [Int64], toastMessage: String? = "Playlist Updated") {
        let previousIds = playlists.first(where: { $0.id == playlistId })?.tracks.map(\.id) ?? []
        do {
            try database.replacePlaylistTracks(playlistId: playlistId, orderedTrackIds: orderedTrackIds)
            playlists = (try? database.fetchPlaylistsWithTracks()) ?? []
            if let toastMessage {
                let removedSome = orderedTrackIds.count < previousIds.count
                if removedSome {
                    showToast(
                        toastMessage,
                        systemImage: "minus.circle",
                        undoTitle: "Undo"
                    ) { [weak self] in
                        self?.replacePlaylistTracks(
                            playlistId: playlistId,
                            orderedTrackIds: previousIds,
                            toastMessage: "Restored Playlist Songs"
                        )
                    }
                } else {
                    showToast(toastMessage, systemImage: "arrow.up.arrow.down")
                }
            }
        } catch {
            Haptics.error()
            showToast("Could not update playlist", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func importM3UPlaylist(from url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }
        let content = (try? String(contentsOf: url, encoding: .utf8))
            ?? (try? String(contentsOf: url, encoding: .isoLatin1))
        guard let content else {
            Haptics.error()
            showToast("Could not read M3U playlist file", systemImage: "exclamationmark.triangle.fill", isError: true)
            return
        }

        let fallbackName = url.deletingPathExtension().lastPathComponent
        let parsed = M3UPlaylistCodec.parseM3U(content: content, availableTracks: tracks)
        let title = parsed.name ?? (fallbackName.isEmpty ? "Imported Playlist" : fallbackName)
        _ = createPlaylist(name: title, details: "Imported from \(url.lastPathComponent)", initialTrackIds: parsed.matchedTrackIds)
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
        Haptics.selection()
        showToast("Cleared Recent Searches", systemImage: "trash")
    }

    // MARK: - Open in Auric

    func importAudioFiles(urls: [URL]) {
        guard !urls.isEmpty else { return }
        var importedCount = 0
        for url in urls {
            if importSingleFileToDocuments(url) {
                importedCount += 1
            }
        }
        if importedCount > 0 {
            Haptics.success()
            showToast(
                "Imported \(importedCount) \(importedCount == 1 ? "Song" : "Songs")",
                systemImage: "square.and.arrow.down"
            )
            rescanAllFolders()
        } else {
            Haptics.error()
            showToast("Could not import selected files", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    func handleIncomingFileURL(_ url: URL, rescanAfterImport: Bool = true) {
        if importSingleFileToDocuments(url) {
            Haptics.success()
            showToast("Imported \"\(url.deletingPathExtension().lastPathComponent)\"", systemImage: "square.and.arrow.down")
            if rescanAfterImport {
                rescanAllFolders()
            }
        } else {
            Haptics.error()
            showToast("Could not import audio file", systemImage: "exclamationmark.triangle.fill", isError: true)
        }
    }

    private func importSingleFileToDocuments(_ url: URL) -> Bool {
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
            return true
        } catch {
            AppLogger.app.error("Failed to import opened file \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: - Reset Essential Settings

    func resetSettingsToDefault() {
        appearanceMode = .system
        hapticsEnabled = true
        nowPlayingCoverStyle = .immersiveHero
        animatedArtworkEnabled = true
        showQualityBadgeInNowPlaying = true
        showTrackQualityInLists = false
        showRecentlyAddedInLibrary = true
        defaultTrackSortOrder = .title
        defaultTrackSortAscending = true
        defaultAlbumSortOrder = .dateAdded
        defaultAlbumSortAscending = false
        defaultArtistSortOrder = .name
        defaultArtistSortAscending = true
        defaultPlaylistListSortOrder = .customOrder
        defaultPlaylistListSortAscending = true
        favoriteTrackSortOrder = .dateAdded
        favoriteTrackSortAscending = false
        playlistSortPreferences = [:]
        resetHomeSectionsToDefault()
        resetLibrarySectionsToDefault()
        audioEngine.bitPerfectMode = true
        audioEngine.gaplessEnabled = true
        audioEngine.replayGainEnabled = false
        audioEngine.eqEnabled = false
        audioEngine.eqPreset = .flat
        audioEngine.preampGainDb = 0.0
        audioEngine.crossfadeEnabled = false
        audioEngine.crossfadeSeconds = 4.0
        showToast("Settings Restored to Default", systemImage: "arrow.counterclockwise")
    }
}
