import PhotosUI
import SwiftUI

struct PlaylistsListView: View {
    @Bindable var appState: AppState
    @State private var showCreateSheet = false
    @State private var showCreateSmartSheet = false
    @State private var showM3UPicker = false
    @State private var newName = ""
    @State private var newDetails = ""
    @State private var newArtworkKey: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var playlistPendingDeletion: PlaylistWithTracks?
    @State private var playlistBeingEdited: PlaylistWithTracks?
    @State private var editedName = ""
    @State private var editedDetails = ""
    @State private var editedArtworkKey: String?
    @State private var editPhotoItem: PhotosPickerItem?
    @State private var filterText = ""

    private var sortOrder: PlaylistListSortOrder {
        appState.defaultPlaylistListSortOrder
    }

    private var sortAscending: Bool {
        appState.defaultPlaylistListSortAscending
    }

    private var displayedPlaylists: [PlaylistWithTracks] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.playlists.filter { pl in
            guard !trimmed.isEmpty else { return true }
            return pl.playlist.name.localizedCaseInsensitiveContains(trimmed) ||
                (pl.playlist.details?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
        return base.sorted { a, b in
            switch sortOrder {
            case .customOrder:
                if a.playlist.sortOrder != b.playlist.sortOrder {
                    return sortAscending
                        ? (a.playlist.sortOrder < b.playlist.sortOrder)
                        : (a.playlist.sortOrder > b.playlist.sortOrder)
                }
            case .name:
                let cmp = Formatters.canonicalSortName(a.playlist.name)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.playlist.name))
                if cmp != .orderedSame {
                    return sortAscending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .dateCreated:
                if a.playlist.createdAt != b.playlist.createdAt {
                    return sortAscending
                        ? (a.playlist.createdAt < b.playlist.createdAt)
                        : (a.playlist.createdAt > b.playlist.createdAt)
                }
            case .recentlyUpdated:
                if a.playlist.updatedAt != b.playlist.updatedAt {
                    return sortAscending
                        ? (a.playlist.updatedAt < b.playlist.updatedAt)
                        : (a.playlist.updatedAt > b.playlist.updatedAt)
                }
            }
            return a.playlist.name.localizedCaseInsensitiveCompare(b.playlist.name) == .orderedAscending
        }
    }

    private var canManuallyReorderPlaylists: Bool {
        sortOrder == .customOrder && sortAscending && filterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        List {
            if appState.playlists.isEmpty {
                ContentUnavailableView {
                    Label("No Playlists", systemImage: "music.note.list")
                } description: {
                    Text("Create a playlist or import an .m3u / .m3u8 playlist from Files.")
                } actions: {
                    Button {
                        newName = ""
                        newDetails = ""
                        newArtworkKey = nil
                        showCreateSheet = true
                    } label: {
                        Text("New Playlist")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 6)
                    }
                    .auricPrimaryGlassButton()
                }
            } else if displayedPlaylists.isEmpty {
                ContentUnavailableView(
                    "No Matching Playlists",
                    systemImage: "magnifyingglass",
                    description: Text("Try searching for a different playlist name.")
                )
            } else {
                Section {
                    HStack {
                        Text("\(displayedPlaylists.count) \(displayedPlaylists.count == 1 ? "Playlist" : "Playlists")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(sortOrder.rawValue) · \(sortOrder.directionLabel(ascending: sortAscending))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .listRowSeparator(.hidden)
                }

                if canManuallyReorderPlaylists {
                    ForEach(displayedPlaylists) { pl in
                        playlistRow(pl)
                    }
                    .onMove { source, destination in
                        var ids = displayedPlaylists.map(\.id)
                        let moving = source.map { ids[$0] }
                        for i in source.sorted(by: >) {
                            ids.remove(at: i)
                        }
                        let dest = min(ids.count, max(0, destination - source.filter { $0 < destination }.count))
                        ids.insert(contentsOf: moving, at: dest)
                        appState.reorderPlaylists(orderedPlaylistIds: ids)
                    }
                } else {
                    ForEach(displayedPlaylists) { pl in
                        playlistRow(pl)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Playlists")
        .searchable(text: $filterText, prompt: "Find in Playlists")
        .confirmationDialog(
            "Delete \"\(playlistPendingDeletion?.playlist.name ?? "Playlist")\"?",
            isPresented: Binding(
                get: { playlistPendingDeletion != nil },
                set: { if !$0 { playlistPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Playlist", role: .destructive) {
                if let pl = playlistPendingDeletion {
                    appState.deletePlaylist(id: pl.id)
                }
                playlistPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                playlistPendingDeletion = nil
            }
        } message: {
            Text("Removing this playlist will not delete any songs from your library.")
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !appState.playlists.isEmpty {
                    if canManuallyReorderPlaylists && appState.playlists.count > 1 {
                        EditButton()
                    }

                    Menu {
                        Section("Sort Playlists By") {
                            ForEach(PlaylistListSortOrder.allCases) { order in
                                Button {
                                    Haptics.selection()
                                    if appState.defaultPlaylistListSortOrder == order {
                                        appState.defaultPlaylistListSortAscending.toggle()
                                    } else {
                                        appState.defaultPlaylistListSortOrder = order
                                        appState.defaultPlaylistListSortAscending = order.defaultAscending
                                    }
                                } label: {
                                    HStack {
                                        Text(order.rawValue)
                                        if appState.defaultPlaylistListSortOrder == order {
                                            Image(systemName: appState.defaultPlaylistListSortAscending ? "chevron.up" : "chevron.down")
                                        }
                                    }
                                }
                            }
                        }

                        Section("Order") {
                            Button {
                                Haptics.selection()
                                appState.defaultPlaylistListSortAscending = true
                            } label: {
                                HStack {
                                    Text(sortOrder.directionLabel(ascending: true))
                                    if sortAscending {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }

                            Button {
                                Haptics.selection()
                                appState.defaultPlaylistListSortAscending = false
                            } label: {
                                HStack {
                                    Text(sortOrder.directionLabel(ascending: false))
                                    if !sortAscending {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .fontWeight(.semibold)
                            .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                    .accessibilityLabel("Sort Playlists")
                }

                Menu {
                    Button {
                        newName = ""
                        newDetails = ""
                        newArtworkKey = nil
                        showCreateSheet = true
                    } label: {
                        Label("New Playlist", systemImage: "music.note.list")
                    }

                    Button {
                        showCreateSmartSheet = true
                    } label: {
                        Label("New Smart Playlist", systemImage: "sparkles")
                    }

                    Divider()

                    Button {
                        showM3UPicker = true
                    } label: {
                        Label("Import M3U Playlist", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("New Playlist")
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            NavigationStack {
                Form {
                    Section {
                        HStack(spacing: 14) {
                            PlaylistMosaicCoverView(
                                artworkKeys: newArtworkKey.map { [$0] } ?? [],
                                cornerRadius: 12,
                                isSmartPlaylist: false
                            )
                            .frame(width: 68, height: 68)

                            VStack(alignment: .leading, spacing: 6) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    Label("Choose Cover Image...", systemImage: "photo.on.rectangle")
                                        .font(.subheadline.weight(.medium))
                                }

                                if newArtworkKey != nil {
                                    Button("Remove Image", role: .destructive) {
                                        newArtworkKey = nil
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                        .padding(.vertical, 4)

                        TextField("Playlist Title", text: $newName)
                        TextField("Description (optional)", text: $newDetails)
                    }
                }
                .navigationTitle("New Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showCreateSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            _ = appState.createPlaylist(
                                name: trimmed,
                                details: newDetails.isEmpty ? nil : newDetails,
                                customArtworkKey: newArtworkKey
                            )
                            showCreateSheet = false
                        }
                        .fontWeight(.semibold)
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onChange(of: selectedPhotoItem) { _, newItem in
                    guard let newItem else { return }
                    Task {
                        if let data = try? await newItem.loadTransferable(type: Data.self),
                           let key = await ArtworkCache.shared.storeArtworkData(data) {
                            await MainActor.run {
                                newArtworkKey = key
                                Haptics.success()
                            }
                        }
                    }
                }
            }
            .presentationDetents([.medium])
            .auricSheetPresentation()
        }
        .sheet(item: $playlistBeingEdited) { pl in
            NavigationStack {
                Form {
                    Section("Cover & Title") {
                        HStack(spacing: 14) {
                            PlaylistMosaicCoverView(
                                artworkKeys: editedArtworkKey.map { [$0] } ?? pl.artworkKeys,
                                cornerRadius: 12,
                                isSmartPlaylist: false
                            )
                            .frame(width: 72, height: 72)

                            VStack(alignment: .leading, spacing: 6) {
                                PhotosPicker(selection: $editPhotoItem, matching: .images) {
                                    Label("Choose Cover Image...", systemImage: "photo.on.rectangle")
                                        .font(.subheadline.weight(.medium))
                                }

                                if editedArtworkKey != nil {
                                    Button("Use Automatic Mosaic Cover", role: .destructive) {
                                        editedArtworkKey = nil
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                        .padding(.vertical, 4)

                        TextField("Playlist Title", text: $editedName)
                        TextField("Description (optional)", text: $editedDetails)
                    }
                }
                .navigationTitle("Edit Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { playlistBeingEdited = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let trimmed = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            appState.updatePlaylist(
                                id: pl.id,
                                name: trimmed,
                                details: editedDetails.isEmpty ? nil : editedDetails,
                                customArtworkKey: editedArtworkKey
                            )
                            playlistBeingEdited = nil
                        }
                        .fontWeight(.semibold)
                        .disabled(editedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onChange(of: editPhotoItem) { _, newItem in
                    guard let newItem else { return }
                    Task {
                        if let data = try? await newItem.loadTransferable(type: Data.self),
                           let key = await ArtworkCache.shared.storeArtworkData(data) {
                            await MainActor.run {
                                editedArtworkKey = key
                                Haptics.success()
                            }
                        }
                    }
                }
            }
            .presentationDetents([.medium])
            .auricSheetPresentation()
        }
        .sheet(isPresented: $showCreateSmartSheet) {
            SmartPlaylistEditorSheet(appState: appState, existingPlaylist: nil)
        }
        .sheet(isPresented: $showM3UPicker) {
            M3UDocumentPicker { url in
                appState.importM3UPlaylist(from: url)
            }
        }
    }

    private func playlistRow(_ pl: PlaylistWithTracks) -> some View {
        NavigationLink {
            PlaylistDetailView(playlistId: pl.id, appState: appState)
        } label: {
            HStack(spacing: 14) {
                PlaylistMosaicCoverView(
                    artworkKeys: pl.artworkKeys,
                    cornerRadius: 9,
                    isSmartPlaylist: pl.playlist.isSmart
                )
                .frame(width: 58, height: 58)
                .shadow(color: Color.black.opacity(0.10), radius: 5, x: 0, y: 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(pl.playlist.name)
                            .font(.body.weight(.medium))
                            .lineLimit(1)

                        if pl.playlist.isSmart {
                            Image(systemName: "sparkles")
                                .font(.caption2)
                                .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }

                    Text("\(pl.tracks.count) \(pl.tracks.count == 1 ? "song" : "songs") · \(Formatters.formatDuration(pl.totalDuration))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 3)
        }
        .contextMenu {
            if let first = pl.tracks.first(where: { $0.isSupported }) {
                Button {
                    Haptics.mediumImpact()
                    appState.audioEngine.play(track: first, inQueue: pl.tracks)
                } label: {
                    Label("Play", systemImage: "play.fill")
                }

                Button {
                    Haptics.mediumImpact()
                    appState.audioEngine.playShuffled(tracks: pl.tracks)
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                }

                Divider()
            }

            if !pl.playlist.isSmart {
                Button {
                    editedName = pl.playlist.name
                    editedDetails = pl.playlist.details ?? ""
                    editedArtworkKey = pl.playlist.customArtworkKey
                    playlistBeingEdited = pl
                } label: {
                    Label("Rename & Edit Cover...", systemImage: "pencil")
                }
            }

            Button(role: .destructive) {
                playlistPendingDeletion = pl
            } label: {
                Label("Delete Playlist...", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                playlistPendingDeletion = pl
            } label: {
                Label("Delete", systemImage: "trash")
            }

            if !pl.playlist.isSmart {
                Button {
                    editedName = pl.playlist.name
                    editedDetails = pl.playlist.details ?? ""
                    editedArtworkKey = pl.playlist.customArtworkKey
                    playlistBeingEdited = pl
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.indigo)
            }
        }
    }
}

struct SmartPlaylistEditorSheet: View {
    @Bindable var appState: AppState
    let existingPlaylist: PlaylistWithTracks?
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var rules: SmartPlaylistRules

    init(appState: AppState, existingPlaylist: PlaylistWithTracks?) {
        self.appState = appState
        self.existingPlaylist = existingPlaylist
        _name = State(initialValue: existingPlaylist?.playlist.name ?? "Favorites Mix")
        _rules = State(initialValue: existingPlaylist?.smartRules ?? SmartPlaylistRules(favoritesOnly: true))
    }

    private var previewCount: Int {
        SmartPlaylistEvaluator.evaluate(rules: rules, against: appState.tracks).count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Playlist Name") {
                    TextField("Name", text: $name)
                }

                Section("Rules") {
                    Toggle("Favorites Only", isOn: $rules.favoritesOnly)
                    Toggle("Lossless Only", isOn: $rules.losslessOnly)
                    Toggle("Hi-Res Lossless Only", isOn: $rules.hiResOnly)

                    LabeledContent("Genre Contains") {
                        TextField("Any Genre", text: $rules.genreContains)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Artist Contains") {
                        TextField("Any Artist", text: $rules.artistContains)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section("Order & Limit") {
                    Picker("Sort By", selection: $rules.sortField) {
                        ForEach(SmartPlaylistSortField.allCases) { field in
                            Text(field.rawValue).tag(field)
                        }
                    }

                    Stepper("Max Songs: \(rules.maxTracksLimit)", value: $rules.maxTracksLimit, in: 10 ... 500, step: 10)
                }

                Section {
                    Text("\(previewCount) matching songs")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(existingPlaylist == nil ? "New Smart Playlist" : "Edit Rules")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        if let existing = existingPlaylist {
                            appState.updateSmartPlaylist(id: existing.id, name: trimmed, rules: rules)
                        } else {
                            appState.createSmartPlaylist(name: trimmed, rules: rules)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .auricSheetPresentation()
    }
}

struct PlaylistDetailView: View {
    let playlistId: Int64
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var showEditHeaderSheet = false
    @State private var showEditSmartSheet = false
    @State private var showAddTracksSheet = false
    @State private var showDeletePlaylistConfirmation = false
    @State private var editedName = ""
    @State private var editedDetails = ""
    @State private var editedArtworkKey: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var filterText = ""

    private var currentPlaylist: PlaylistWithTracks? {
        appState.playlists.first(where: { $0.id == playlistId })
    }

    private var sortPref: PlaylistSortPreference {
        appState.sortPreference(forPlaylistId: playlistId)
    }

    private func updateSortPreference(order: PlaylistTrackSortOrder, ascending: Bool) {
        Haptics.selection()
        appState.setSortPreference(
            PlaylistSortPreference(order: order, ascending: ascending),
            forPlaylistId: playlistId
        )
    }

    private var isManualCustomOrderActive: Bool {
        sortPref.order == .customOrder && sortPref.ascending && filterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func sortedAndFilteredTracks(for pl: PlaylistWithTracks) -> [EffectiveTrack] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = pl.tracks.filter { track in
            guard !trimmed.isEmpty else { return true }
            return track.title.localizedCaseInsensitiveContains(trimmed) ||
                track.artist.localizedCaseInsensitiveContains(trimmed) ||
                track.album.localizedCaseInsensitiveContains(trimmed)
        }

        let order = sortPref.order
        let ascending = sortPref.ascending

        if order == .customOrder {
            return ascending ? base : Array(base.reversed())
        }

        return base.sorted { a, b in
            switch order {
            case .customOrder:
                return true
            case .title:
                let cmp = Formatters.canonicalSortName(a.title)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.title))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .artist:
                let cmp = Formatters.canonicalSortName(a.artist)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.artist))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .album:
                let cmp = Formatters.canonicalSortName(a.album)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.album))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                let trkA = a.trackNumber ?? Int.max
                let trkB = b.trackNumber ?? Int.max
                if trkA != trkB {
                    return ascending ? (trkA < trkB) : (trkA > trkB)
                }
            case .duration:
                if a.duration != b.duration {
                    return ascending ? (a.duration < b.duration) : (a.duration > b.duration)
                }
            case .dateAdded:
                let dA = pl.addedDate(for: a)
                let dB = pl.addedDate(for: b)
                if dA != dB {
                    return ascending ? (dA < dB) : (dA > dB)
                }
            case .trackNumber:
                switch (a.trackNumber, b.trackNumber) {
                case let (tA?, tB?):
                    if tA != tB {
                        return ascending ? (tA < tB) : (tA > tB)
                    }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            }
            return Formatters.canonicalSortName(a.title)
                .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.title)) == .orderedAscending
        }
    }

    var body: some View {
        List {
            if let pl = currentPlaylist {
                let displayedTracks = sortedAndFilteredTracks(for: pl)

                Section {
                    VStack(spacing: 18) {
                        Button {
                            guard !pl.playlist.isSmart else { return }
                            Haptics.lightImpact()
                            editedName = pl.playlist.name
                            editedDetails = pl.playlist.details ?? ""
                            editedArtworkKey = pl.playlist.customArtworkKey
                            showEditHeaderSheet = true
                        } label: {
                            PlaylistMosaicCoverView(
                                artworkKeys: pl.artworkKeys,
                                cornerRadius: 14,
                                isSmartPlaylist: pl.playlist.isSmart
                            )
                            .frame(width: 244, height: 244)
                            .shadow(color: .black.opacity(0.28), radius: 22, x: 0, y: 12)
                        }
                        .buttonStyle(.plain)

                        VStack(spacing: 6) {
                            Text(pl.playlist.name)
                                .font(.title2.bold())
                                .multilineTextAlignment(.center)

                            if let details = pl.playlist.details, !details.isEmpty {
                                Text(details)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 12)
                            }

                            HStack(spacing: 6) {
                                Text("\(pl.tracks.count) \(pl.tracks.count == 1 ? "song" : "songs")")
                                Text("·")
                                Text(Formatters.formatDuration(pl.totalDuration))
                                if pl.losslessCount > 0 {
                                    Text("·")
                                    HStack(spacing: 3) {
                                        Image(systemName: "waveform")
                                            .font(.system(size: 9, weight: .bold))
                                        Text(pl.losslessCount == pl.tracks.count ? "Lossless" : "\(pl.losslessCount) Lossless")
                                    }
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        }

                        if !displayedTracks.isEmpty {
                            AuricPlayShuffleBar(
                                onPlay: {
                                    if let first = displayedTracks.first(where: { $0.isSupported }) {
                                        appState.audioEngine.play(track: first, inQueue: displayedTracks)
                                    }
                                },
                                onShuffle: {
                                    appState.audioEngine.playShuffled(tracks: displayedTracks)
                                }
                            )
                        } else if !pl.playlist.isSmart && pl.tracks.isEmpty {
                            Button {
                                Haptics.lightImpact()
                                showAddTracksSheet = true
                            } label: {
                                Label("Add Songs", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 10)
                                    .background(AuricTheme.appleMusicRed, in: Capsule())
                            }
                            .buttonStyle(ScaleTouchButtonStyle())
                        }

                        if !pl.tracks.isEmpty {
                            HStack {
                                playlistSortMenu(for: pl, displayedTracks: displayedTracks)

                                Spacer()

                                if !pl.playlist.isSmart && (sortPref.order != .customOrder || !sortPref.ascending) {
                                    Button {
                                        updateSortPreference(order: .customOrder, ascending: true)
                                    } label: {
                                        Text("Reset to Manual")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(AuricTheme.appleMusicRed)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    if !pl.tracks.isEmpty && displayedTracks.isEmpty {
                        ContentUnavailableView(
                            "No Matching Songs",
                            systemImage: "magnifyingglass",
                            description: Text("No songs in this playlist match \"\(filterText)\".")
                        )
                    } else if pl.playlist.isSmart {
                        ForEach(displayedTracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: displayedTracks)
                        }
                    } else if isManualCustomOrderActive {
                        ForEach(displayedTracks) { track in
                            TrackRowView(
                                track: track,
                                appState: appState,
                                queueContext: displayedTracks,
                                onRemoveFromPlaylist: {
                                    appState.removeTrack(track.id, fromPlaylist: pl.id)
                                }
                            )
                        }
                        .onMove { source, destination in
                            var ids = pl.tracks.map { $0.id }
                            let moving = source.map { ids[$0] }
                            for i in source.sorted(by: >) {
                                ids.remove(at: i)
                            }
                            let dest = min(ids.count, max(0, destination - source.filter { $0 < destination }.count))
                            ids.insert(contentsOf: moving, at: dest)
                            Haptics.selection()
                            appState.replacePlaylistTracks(
                                playlistId: pl.id,
                                orderedTrackIds: ids,
                                toastMessage: "Playlist Order Updated"
                            )
                        }
                        .onDelete { offsets in
                            var ids = pl.tracks.map { $0.id }
                            for i in offsets.sorted(by: >) where i < ids.count {
                                ids.remove(at: i)
                            }
                            Haptics.selection()
                            appState.replacePlaylistTracks(
                                playlistId: pl.id,
                                orderedTrackIds: ids,
                                toastMessage: "Removed from Playlist"
                            )
                        }
                    } else {
                        // Non-custom sort or active search: display sorted tracks without overwriting manual order
                        ForEach(displayedTracks) { track in
                            TrackRowView(
                                track: track,
                                appState: appState,
                                queueContext: displayedTracks,
                                onRemoveFromPlaylist: {
                                    appState.removeTrack(track.id, fromPlaylist: pl.id)
                                }
                            )
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    appState.removeTrack(track.id, fromPlaylist: pl.id)
                                } label: {
                                    Label("Remove", systemImage: "minus.circle")
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .searchable(text: $filterText, prompt: "Find in Playlist")
        .background(alignment: .top) {
            if let key = currentPlaylist?.artworkKeys.first, !key.isEmpty {
                ArtworkImageView(artworkKey: key, cornerRadius: 0)
                    .frame(height: 410)
                    .blur(radius: 78)
                    .opacity(0.28)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.55), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Delete \"\(currentPlaylist?.playlist.name ?? "Playlist")\"?",
            isPresented: $showDeletePlaylistConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Playlist", role: .destructive) {
                appState.deletePlaylist(id: playlistId)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removing this playlist will not delete any songs from your library.")
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let pl = currentPlaylist {
                    if !pl.playlist.isSmart {
                        if !pl.tracks.isEmpty && isManualCustomOrderActive {
                            EditButton()
                        }

                        Button {
                            showAddTracksSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .fontWeight(.semibold)
                        }
                        .accessibilityLabel("Add Songs to Playlist")
                    }

                    Menu {
                        if pl.playlist.isSmart {
                            Button {
                                showEditSmartSheet = true
                            } label: {
                                Label("Edit Smart Rules", systemImage: "sparkles")
                            }
                        } else {
                            Button {
                                editedName = pl.playlist.name
                                editedDetails = pl.playlist.details ?? ""
                                editedArtworkKey = pl.playlist.customArtworkKey
                                showEditHeaderSheet = true
                            } label: {
                                Label("Rename & Edit Cover...", systemImage: "pencil")
                            }

                            Button {
                                showAddTracksSheet = true
                            } label: {
                                Label("Add Songs...", systemImage: "plus")
                            }

                            if sortPref.order != .customOrder || !sortPref.ascending {
                                Button {
                                    let sortedIds = sortedAndFilteredTracks(for: pl).map(\.id)
                                    guard sortedIds.count == pl.tracks.count else { return }
                                    appState.replacePlaylistTracks(
                                        playlistId: pl.id,
                                        orderedTrackIds: sortedIds,
                                        toastMessage: "Saved as Custom Order"
                                    )
                                    updateSortPreference(order: .customOrder, ascending: true)
                                } label: {
                                    Label("Save Current Sort as Custom Order", systemImage: "arrow.up.arrow.down.circle")
                                }
                            }
                        }

                        if !pl.tracks.isEmpty {
                            let displayed = sortedAndFilteredTracks(for: pl)
                            Button {
                                for track in displayed.reversed() where track.isSupported {
                                    appState.audioEngine.playNext(track)
                                }
                            } label: {
                                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                            }
                        }

                        ShareLink(
                            item: M3UPlaylistCodec.exportM3U8(playlistName: pl.playlist.name, tracks: pl.tracks),
                            preview: SharePreview("\(pl.playlist.name).m3u8")
                        ) {
                            Label("Export Playlist (.m3u8)", systemImage: "square.and.arrow.up")
                        }

                        Divider()

                        Button(role: .destructive) {
                            showDeletePlaylistConfirmation = true
                        } label: {
                            Label("Delete Playlist...", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .sheet(isPresented: $showEditHeaderSheet) {
            NavigationStack {
                Form {
                    Section("Cover & Title") {
                        HStack(spacing: 14) {
                            PlaylistMosaicCoverView(
                                artworkKeys: editedArtworkKey.map { [$0] } ?? (currentPlaylist?.artworkKeys ?? []),
                                cornerRadius: 12,
                                isSmartPlaylist: false
                            )
                            .frame(width: 72, height: 72)

                            VStack(alignment: .leading, spacing: 6) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    Label("Choose Cover Image...", systemImage: "photo.on.rectangle")
                                        .font(.subheadline.weight(.medium))
                                }

                                if editedArtworkKey != nil {
                                    Button("Use Automatic Mosaic Cover", role: .destructive) {
                                        editedArtworkKey = nil
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                        .padding(.vertical, 4)

                        TextField("Playlist Title", text: $editedName)
                        TextField("Description (optional)", text: $editedDetails)
                    }
                }
                .navigationTitle("Edit Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditHeaderSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let trimmed = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            appState.updatePlaylist(
                                id: playlistId,
                                name: trimmed,
                                details: editedDetails.isEmpty ? nil : editedDetails,
                                customArtworkKey: editedArtworkKey
                            )
                            showEditHeaderSheet = false
                        }
                        .fontWeight(.semibold)
                        .disabled(editedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onChange(of: selectedPhotoItem) { _, newItem in
                    guard let newItem else { return }
                    Task {
                        if let data = try? await newItem.loadTransferable(type: Data.self),
                           let key = await ArtworkCache.shared.storeArtworkData(data) {
                            await MainActor.run {
                                editedArtworkKey = key
                                Haptics.success()
                            }
                        }
                    }
                }
            }
            .presentationDetents([.medium])
            .auricSheetPresentation()
        }
        .sheet(isPresented: $showEditSmartSheet) {
            if let pl = currentPlaylist {
                SmartPlaylistEditorSheet(appState: appState, existingPlaylist: pl)
            }
        }
        .sheet(isPresented: $showAddTracksSheet) {
            PlaylistAddSongsSheet(playlistId: playlistId, appState: appState)
        }
    }

    private func playlistSortMenu(for pl: PlaylistWithTracks, displayedTracks: [EffectiveTrack]) -> some View {
        Menu {
            Section("Sort Songs By") {
                ForEach(PlaylistTrackSortOrder.allCases) { order in
                    Button {
                        if sortPref.order == order {
                            updateSortPreference(order: order, ascending: !sortPref.ascending)
                        } else {
                            updateSortPreference(order: order, ascending: order.defaultAscending)
                        }
                    } label: {
                        HStack {
                            Text(order.rawValue)
                            if sortPref.order == order {
                                Image(systemName: sortPref.ascending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            }

            Section("Order") {
                Button {
                    updateSortPreference(order: sortPref.order, ascending: true)
                } label: {
                    HStack {
                        Text(sortPref.order.directionLabel(ascending: true))
                        if sortPref.ascending {
                            Image(systemName: "checkmark")
                        }
                    }
                }

                Button {
                    updateSortPreference(order: sortPref.order, ascending: false)
                } label: {
                    HStack {
                        Text(sortPref.order.directionLabel(ascending: false))
                        if !sortPref.ascending {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            if !pl.playlist.isSmart && (sortPref.order != .customOrder || !sortPref.ascending) && displayedTracks.count == pl.tracks.count {
                Section {
                    Button {
                        appState.replacePlaylistTracks(
                            playlistId: pl.id,
                            orderedTrackIds: displayedTracks.map(\.id),
                            toastMessage: "Saved as Custom Order"
                        )
                        updateSortPreference(order: .customOrder, ascending: true)
                    } label: {
                        Label("Save Current Sort as Custom Order", systemImage: "checkmark.circle")
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 11, weight: .bold))
                Text("Sort: \(sortPref.order.rawValue) (\(sortPref.order.directionLabel(ascending: sortPref.ascending)))")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary.opacity(0.84))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.14), in: Capsule())
        }
    }
}

// MARK: - Rich Multi-Song Playlist Picker Sheet

struct PlaylistAddSongsSheet: View {
    let playlistId: Int64
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var hideAlreadyAdded = false
    @State private var sortOrder: TrackSortOrder = .title
    @State private var sortAscending: Bool = true
    @State private var isBatchSelectMode = false
    @State private var selectedBatchTrackIds: Set<Int64> = []

    private var currentPlaylist: PlaylistWithTracks? {
        appState.playlists.first(where: { $0.id == playlistId })
    }

    private var existingIds: Set<Int64> {
        Set(currentPlaylist?.tracks.map(\.id) ?? [])
    }

    private var candidateTracks: [EffectiveTrack] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.tracks.filter { track in
            if hideAlreadyAdded && existingIds.contains(track.id) {
                return false
            }
            guard !trimmed.isEmpty else { return true }
            return track.title.localizedCaseInsensitiveContains(trimmed) ||
                track.artist.localizedCaseInsensitiveContains(trimmed) ||
                track.album.localizedCaseInsensitiveContains(trimmed)
        }
        return sortOrder.sort(base, ascending: sortAscending)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Picker("Filter", selection: $hideAlreadyAdded) {
                        Text("All Songs").tag(false)
                        Text("Not Added").tag(true)
                    }
                    .pickerStyle(.segmented)

                    AuricTrackSortMenuButton(sortOrder: $sortOrder, ascending: $sortAscending)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider()

                if candidateTracks.isEmpty {
                    ContentUnavailableView(
                        hideAlreadyAdded ? "All Songs Added" : "No Matching Songs",
                        systemImage: hideAlreadyAdded ? "checkmark.circle" : "music.note",
                        description: Text(hideAlreadyAdded ? "Every song matching your filter is already in this playlist." : "Try a different search query.")
                    )
                } else {
                    List(candidateTracks) { track in
                        let isAlreadyInPlaylist = existingIds.contains(track.id)
                        let isSelectedForBatch = selectedBatchTrackIds.contains(track.id)

                        Button {
                            if isBatchSelectMode {
                                guard !isAlreadyInPlaylist else { return }
                                Haptics.selection()
                                if isSelectedForBatch {
                                    selectedBatchTrackIds.remove(track.id)
                                } else {
                                    selectedBatchTrackIds.insert(track.id)
                                }
                            } else {
                                if isAlreadyInPlaylist {
                                    appState.removeTrack(track.id, fromPlaylist: playlistId)
                                } else {
                                    appState.addTrack(track.id, toPlaylist: playlistId)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 6)
                                    .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(isAlreadyInPlaylist && isBatchSelectMode ? .secondary : .primary)
                                        .lineLimit(1)

                                    Text("\(track.artist) · \(track.album)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if isBatchSelectMode {
                                    if isAlreadyInPlaylist {
                                        Text("Added")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.secondary.opacity(0.14), in: Capsule())
                                    } else {
                                        Image(systemName: isSelectedForBatch ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 21))
                                            .foregroundStyle(isSelectedForBatch ? AuricTheme.appleMusicRed : .secondary)
                                    }
                                } else {
                                    Image(systemName: isAlreadyInPlaylist ? "checkmark.circle.fill" : "plus.circle")
                                        .font(.system(size: 21))
                                        .foregroundStyle(AuricTheme.appleMusicRed)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isBatchSelectMode && !selectedBatchTrackIds.isEmpty {
                    Button {
                        let orderedIds = candidateTracks
                            .map(\.id)
                            .filter { selectedBatchTrackIds.contains($0) }
                        appState.addTracks(orderedIds, toPlaylist: playlistId)
                        selectedBatchTrackIds.removeAll()
                        dismiss()
                    } label: {
                        Text("Add \(selectedBatchTrackIds.count) \(selectedBatchTrackIds.count == 1 ? "Song" : "Songs") to Playlist")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(AuricTheme.appleMusicRed, in: Capsule())
                            .shadow(color: Color.black.opacity(0.22), radius: 10, x: 0, y: 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                }
            }
            .navigationTitle("Add Songs")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search Songs, Artists, or Albums")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isBatchSelectMode ? "Single Tap" : "Select Multiple") {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.22)) {
                            isBatchSelectMode.toggle()
                            selectedBatchTrackIds.removeAll()
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AuricTheme.appleMusicRed)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .auricSheetPresentation()
    }
}
