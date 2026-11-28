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
                    Text("Create a standard playlist, a rule-based Smart Playlist, or import an existing .m3u / .m3u8 file.")
                } actions: {
                    HStack(spacing: 12) {
                        Button {
                            showCreateSheet = true
                        } label: {
                            Text("New Playlist")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            showCreateSmartSheet = true
                        } label: {
                            Label("Smart Playlist", systemImage: "sparkles")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else {
                ForEach(appState.playlists) { pl in
                    NavigationLink {
                        PlaylistDetailView(playlistId: pl.id, appState: appState)
                    } label: {
                        HStack(spacing: 14) {
                            PlaylistMosaicCoverView(
                                artworkKeys: pl.artworkKeys,
                                cornerRadius: 10,
                                isSmartPlaylist: pl.playlist.isSmart
                            )
                            .frame(width: 56, height: 56)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(pl.playlist.name)
                                        .font(.headline)
                                    if pl.playlist.isSmart {
                                        Image(systemName: "sparkles")
                                            .font(.caption2)
                                            .foregroundStyle(AuricTheme.hiResGold)
                                    }
                                }
                                Text("\(pl.tracks.count) songs • \(Formatters.formatDuration(pl.totalDuration))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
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
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showM3UPicker = true
                } label: {
                    Label("Import M3U", systemImage: "square.and.arrow.down")
                }

                Menu {
                    Button {
                        newName = ""
                        newDetails = ""
                        showCreateSheet = true
                    } label: {
                        Label("New Standard Playlist", systemImage: "music.note.list")
                    }

                    Button {
                        showCreateSmartSheet = true
                    } label: {
                        Label("New Smart Playlist...", systemImage: "sparkles")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            NavigationStack {
                Form {
                    Section("Playlist Info") {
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
        _name = State(initialValue: existingPlaylist?.playlist.name ?? "Hi-Res Favorites")
        _rules = State(initialValue: existingPlaylist?.smartRules ?? SmartPlaylistRules(hiResOnly: true))
    }

    private var previewCount: Int {
        SmartPlaylistEvaluator.evaluate(rules: rules, against: appState.tracks).count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Smart Playlist Name") {
                    TextField("Name", text: $name)
                }

                Section("Audio Fidelity & Status Rules") {
                    Toggle("Hi-Res Lossless Only (>16-bit or >48kHz)", isOn: $rules.hiResOnly)
                    Toggle("Lossless Only", isOn: $rules.losslessOnly)
                    Toggle("Favorites Only", isOn: $rules.favoritesOnly)

                    Picker("Minimum Sample Rate", selection: $rules.minimumSampleRateHz) {
                        Text("Any Rate").tag(0)
                        Text("44.1 kHz+").tag(44_100)
                        Text("48 kHz+").tag(48_000)
                        Text("88.2 kHz+").tag(88_200)
                        Text("96 kHz+").tag(96_000)
                        Text("192 kHz").tag(192_000)
                    }
                }

                Section("Tag Filters") {
                    LabeledContent("Genre Contains") {
                        TextField("Any Genre", text: $rules.genreContains)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Artist Contains") {
                        TextField("Any Artist", text: $rules.artistContains)
                            .multilineTextAlignment(.trailing)
                    }
                    Stepper("Min Play Count: \(rules.minimumPlayCount)", value: $rules.minimumPlayCount, in: 0 ... 100)
                }

                Section("Sorting & Limit") {
                    Picker("Sort By", selection: $rules.sortField) {
                        ForEach(SmartPlaylistSortField.allCases) { field in
                            Text(field.rawValue).tag(field)
                        }
                    }

                    Stepper("Max Songs: \(rules.maxTracksLimit)", value: $rules.maxTracksLimit, in: 10 ... 500, step: 10)
                }

                Section {
                    HStack {
                        Image(systemName: "sparkles")
                            .foregroundStyle(AuricTheme.hiResGold)
                        Text("Live Preview: \(previewCount) matching tracks")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .navigationTitle(existingPlaylist == nil ? "New Smart Playlist" : "Edit Smart Rules")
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
                    VStack(spacing: 16) {
                        PlaylistMosaicCoverView(
                            artworkKeys: pl.artworkKeys,
                            cornerRadius: 18,
                            isSmartPlaylist: pl.playlist.isSmart
                        )
                        .frame(width: 210, height: 210)
                        .shadow(color: .black.opacity(0.3), radius: 18, x: 0, y: 10)

                        VStack(spacing: 4) {
                            HStack(spacing: 6) {
                                Text(pl.playlist.name)
                                    .font(.title2.bold())
                                    .multilineTextAlignment(.center)
                                if pl.playlist.isSmart {
                                    Image(systemName: "sparkles")
                                        .foregroundStyle(AuricTheme.hiResGold)
                                }
                            }

                            if let details = pl.playlist.details, !details.isEmpty {
                                Text(details)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }

                            Text("\(pl.tracks.count) songs • \(Formatters.formatDuration(pl.totalDuration))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 14) {
                            Button {
                                if let first = pl.tracks.first(where: { $0.isSupported }) {
                                    Haptics.mediumImpact()
                                    appState.audioEngine.play(track: first, inQueue: pl.tracks)
                                }
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Capsule().fill(AuricTheme.defaultPinkRed))
                            }
                            .buttonStyle(.plain)

                            Button {
                                Haptics.mediumImpact()
                                appState.audioEngine.playShuffled(tracks: pl.tracks)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.headline)
                                    .foregroundStyle(AuricTheme.defaultPinkRed)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Capsule().fill(AuricTheme.defaultPinkRed.opacity(0.15)))
                            }
                            .buttonStyle(.plain)
                        }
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
                        }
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
                                showEditHeaderSheet = true
                            } label: {
                                Label("Edit Name & Description", systemImage: "pencil")
                            }
                        }

                        ShareLink(
                            item: M3UPlaylistCodec.exportM3U8(playlistName: pl.playlist.name, tracks: pl.tracks),
                            preview: SharePreview("\(pl.playlist.name).m3u8")
                        ) {
                            Label("Export as .M3U8", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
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
                                .foregroundStyle(AuricTheme.defaultPinkRed)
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
        }
    }
}
