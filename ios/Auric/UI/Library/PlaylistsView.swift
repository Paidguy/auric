import SwiftUI

struct PlaylistsListView: View {
    @Bindable var appState: AppState
    @State private var showCreateSheet = false
    @State private var showCreateSmartSheet = false
    @State private var showM3UPicker = false
    @State private var newName = ""
    @State private var newDetails = ""

    var body: some View {
        List {
            if appState.playlists.isEmpty {
                ContentUnavailableView {
                    Label("No Playlists", systemImage: "music.note.list")
                } description: {
                    Text("Create a playlist or import an .m3u / .m3u8 playlist from Files.")
                } actions: {
                    Button {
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
            } else {
                ForEach(appState.playlists) { pl in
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
                                Text(pl.playlist.name)
                                    .font(.body.weight(.medium))
                                Text("\(pl.tracks.count) songs · \(Formatters.formatDuration(pl.totalDuration))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            appState.deletePlaylist(id: pl.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Playlists")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        newName = ""
                        newDetails = ""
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
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            NavigationStack {
                Form {
                    Section {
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
                            appState.createPlaylist(
                                name: trimmed,
                                details: newDetails.isEmpty ? nil : newDetails
                            )
                            showCreateSheet = false
                        }
                        .fontWeight(.semibold)
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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

    @State private var showEditHeaderSheet = false
    @State private var showEditSmartSheet = false
    @State private var showAddTracksSheet = false
    @State private var editedName = ""
    @State private var editedDetails = ""

    private var currentPlaylist: PlaylistWithTracks? {
        appState.playlists.first(where: { $0.id == playlistId })
    }

    var body: some View {
        List {
            if let pl = currentPlaylist {
                Section {
                    VStack(spacing: 18) {
                        PlaylistMosaicCoverView(
                            artworkKeys: pl.artworkKeys,
                            cornerRadius: 14,
                            isSmartPlaylist: pl.playlist.isSmart
                        )
                        .frame(width: 244, height: 244)
                        .shadow(color: .black.opacity(0.28), radius: 22, x: 0, y: 12)

                        VStack(spacing: 5) {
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

                            Text("\(pl.tracks.count) \(pl.tracks.count == 1 ? "song" : "songs") · \(Formatters.formatDuration(pl.totalDuration))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        AuricPlayShuffleBar(
                            onPlay: {
                                if let first = pl.tracks.first(where: { $0.isSupported }) {
                                    appState.audioEngine.play(track: first, inQueue: pl.tracks)
                                }
                            },
                            onShuffle: {
                                appState.audioEngine.playShuffled(tracks: pl.tracks)
                            }
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    if pl.playlist.isSmart {
                        ForEach(pl.tracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: pl.tracks)
                        }
                    } else {
                        ForEach(pl.tracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: pl.tracks)
                        }
                        .onMove { source, destination in
                            var ids = pl.tracks.map { $0.id }
                            let moving = source.map { ids[$0] }
                            for i in source.sorted(by: >) {
                                ids.remove(at: i)
                            }
                            let dest = min(ids.count, max(0, destination - source.filter { $0 < destination }.count))
                            ids.insert(contentsOf: moving, at: dest)
                            appState.replacePlaylistTracks(playlistId: pl.id, orderedTrackIds: ids)
                        }
                        .onDelete { offsets in
                            var ids = pl.tracks.map { $0.id }
                            for i in offsets.sorted(by: >) where i < ids.count {
                                ids.remove(at: i)
                            }
                            appState.replacePlaylistTracks(playlistId: pl.id, orderedTrackIds: ids)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let pl = currentPlaylist {
                    if !pl.playlist.isSmart {
                        EditButton()

                        Button {
                            showAddTracksSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .fontWeight(.semibold)
                        }
                    }

                    Menu {
                        if pl.playlist.isSmart {
                            Button {
                                showEditSmartSheet = true
                            } label: {
                                Label("Edit Rules", systemImage: "sparkles")
                            }
                        } else {
                            Button {
                                editedName = pl.playlist.name
                                editedDetails = pl.playlist.details ?? ""
                                showEditHeaderSheet = true
                            } label: {
                                Label("Edit Playlist", systemImage: "pencil")
                            }
                        }

                        ShareLink(
                            item: M3UPlaylistCodec.exportM3U8(playlistName: pl.playlist.name, tracks: pl.tracks),
                            preview: SharePreview("\(pl.playlist.name).m3u8")
                        ) {
                            Label("Export Playlist", systemImage: "square.and.arrow.up")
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
                    TextField("Playlist Title", text: $editedName)
                    TextField("Description", text: $editedDetails)
                }
                .navigationTitle("Edit Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditHeaderSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            appState.updatePlaylist(
                                id: playlistId,
                                name: editedName,
                                details: editedDetails.isEmpty ? nil : editedDetails
                            )
                            showEditHeaderSheet = false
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
            NavigationStack {
                List(appState.tracks) { track in
                    Button {
                        appState.addTrack(track.id, toPlaylist: playlistId)
                    } label: {
                        HStack {
                            ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 6)
                                .frame(width: 40, height: 40)
                            VStack(alignment: .leading) {
                                Text(track.title)
                                    .font(.subheadline.weight(.medium))
                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .navigationTitle("Add Songs")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showAddTracksSheet = false }
                    }
                }
            }
            .auricSheetPresentation()
        }
    }
}
