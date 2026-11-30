import PhotosUI
import SwiftUI

struct TrackInfoSheetView: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var artist: String
    @State private var albumArtist: String
    @State private var album: String
    @State private var trackNumberText: String
    @State private var discNumberText: String
    @State private var yearText: String
    @State private var genre: String
    @State private var composer: String
    @State private var customArtworkKey: String?

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showArtworkFileImporter = false
    @State private var pendingCropImage: CroppableCoverImageItem?
    @State private var statusMessage: String?

    init(track: EffectiveTrack, appState: AppState) {
        self.track = track
        self.appState = appState
        _title = State(initialValue: track.title)
        _artist = State(initialValue: track.artist)
        _albumArtist = State(initialValue: track.albumArtist)
        _album = State(initialValue: track.album)
        _trackNumberText = State(initialValue: track.trackNumber.map(String.init) ?? "")
        _discNumberText = State(initialValue: track.discNumber.map(String.init) ?? "")
        _yearText = State(initialValue: track.year.map(String.init) ?? "")
        _genre = State(initialValue: track.genre ?? "")
        _composer = State(initialValue: track.composer ?? "")
        _customArtworkKey = State(initialValue: track.overrideRecord?.customArtworkKey)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        ArtworkImageView(artworkKey: customArtworkKey ?? track.artworkKey, cornerRadius: 12)
                            .frame(width: 72, height: 72)
                            .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(title.isEmpty ? track.title : title)
                                .font(.headline)
                                .lineLimit(1)
                            Text(artist.isEmpty ? track.artist : artist)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(track.qualityBadge)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : AuricTheme.appleMusicRed)
                        }
                    }
                    .padding(.vertical, 4)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Choose Artwork from Photos...", systemImage: "photo.on.rectangle")
                    }

                    Button {
                        showArtworkFileImporter = true
                    } label: {
                        Label("Import Artwork from Files...", systemImage: "folder")
                    }

                    if let currentKey = customArtworkKey ?? track.artworkKey {
                        Button {
                            Task {
                                if let image = await ArtworkCache.shared.image(forKey: currentKey) {
                                    await MainActor.run {
                                        Haptics.selection()
                                        pendingCropImage = CroppableCoverImageItem(image: image)
                                    }
                                }
                            }
                        } label: {
                            Label("Crop & Adjust Artwork...", systemImage: "crop.rotate")
                        }
                    }

                    if customArtworkKey != nil {
                        Button(role: .destructive) {
                            customArtworkKey = nil
                            statusMessage = "Custom artwork removed."
                        } label: {
                            Label("Remove Custom Artwork", systemImage: "trash")
                        }
                    }

                    if let msg = statusMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    LabeledContent("Title") {
                        TextField("Title", text: $title)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Artist") {
                        TextField("Artist", text: $artist)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Album Artist") {
                        TextField("Album Artist", text: $albumArtist)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Album") {
                        TextField("Album", text: $album)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Composer") {
                        TextField("Composer", text: $composer)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Track #") {
                        TextField("Track", text: $trackNumberText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Disc #") {
                        TextField("Disc", text: $discNumberText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Year") {
                        TextField("Year", text: $yearText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Genre") {
                        TextField("Genre", text: $genre)
                            .multilineTextAlignment(.trailing)
                    }

                    if track.overrideRecord != nil || customArtworkKey != nil {
                        Button(role: .destructive) {
                            appState.resetMetadataOverride(for: track)
                            dismiss()
                        } label: {
                            Label("Reset to Original File Tags", systemImage: "arrow.counterclockwise")
                        }
                    }
                } header: {
                    Text("Metadata & Credits")
                } footer: {
                    Text("Changes update your local Auric library without altering your original audio files.")
                }

                Section("Audio File") {
                    LabeledContent("Format", value: track.codec.uppercased())
                    if let bitDepth = track.bitDepth {
                        LabeledContent("Resolution", value: "\(bitDepth)-bit / \(Formatters.formatSampleRate(track.sampleRate))")
                    } else {
                        LabeledContent("Sample Rate", value: Formatters.formatSampleRate(track.sampleRate))
                    }
                    if let kbps = track.bitrateKbps {
                        LabeledContent("Bitrate", value: "\(kbps) kbps")
                    }
                    LabeledContent("Channels", value: track.channels == 1 ? "Mono" : "\(track.channels) Channels")
                    LabeledContent("Duration", value: Formatters.formatDuration(track.duration))
                    LabeledContent("File Size", value: Formatters.formatFileSize(track.raw.fileSize))
                    LabeledContent("Play Count", value: "\(track.raw.playCount)")
                }
            }
            .navigationTitle("Song Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Haptics.success()
                        saveOverrides()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        await MainActor.run {
                            self.selectedPhotoItem = nil
                            self.pendingCropImage = CroppableCoverImageItem(image: uiImage)
                        }
                    }
                }
            }
            .fileImporter(
                isPresented: $showArtworkFileImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                let didStart = url.startAccessingSecurityScopedResource()
                defer {
                    if didStart { url.stopAccessingSecurityScopedResource() }
                }
                if let data = try? Data(contentsOf: url),
                   let uiImage = UIImage(data: data) {
                    self.pendingCropImage = CroppableCoverImageItem(image: uiImage)
                }
            }
            .sheet(item: $pendingCropImage) { item in
                PlaylistCoverCropperSheet(sourceImage: item.image) { croppedData in
                    Task {
                        if let key = await ArtworkCache.shared.storeArtworkData(croppedData) {
                            await MainActor.run {
                                self.customArtworkKey = key
                                self.statusMessage = "Custom cropped artwork applied."
                                Haptics.success()
                            }
                        }
                    }
                }
            }
        }
        .auricSheetPresentation()
    }

    private func saveOverrides() {
        let overrideRecord = MetadataOverrideRecord(
            trackId: track.id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : title,
            artist: artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : artist,
            albumArtist: albumArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : albumArtist,
            album: album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : album,
            trackNumber: Int(trackNumberText),
            discNumber: Int(discNumberText) ?? track.discNumber,
            year: Int(yearText),
            genre: genre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : genre,
            composer: composer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : composer,
            comment: track.comment,
            customArtworkKey: customArtworkKey,
            updatedAt: Date()
        )
        appState.saveMetadataOverride(overrideRecord)
    }
}

struct AddToPlaylistSheetView: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var newPlaylistName = ""
    @State private var isCreatingNew = false
    @State private var isMultiSelectMode = false
    @State private var selectedPlaylistIds: Set<Int64> = []
    @State private var searchText = ""

    private var editablePlaylists: [PlaylistWithTracks] {
        let base = appState.playlists.filter { !$0.playlist.isSmart }
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        return base.filter { $0.playlist.name.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        NavigationStack {
            List {
                // Song Header Card
                Section {
                    HStack(spacing: 12) {
                        ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                            .frame(width: 48, height: 48)
                            .shadow(color: .black.opacity(0.14), radius: 5, x: 0, y: 2)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                }

                // Inline Create New Playlist Section
                Section {
                    if isCreatingNew {
                        HStack(spacing: 10) {
                            Image(systemName: "music.note.list")
                                .foregroundStyle(AuricTheme.appleMusicRed)

                            TextField("Playlist Title", text: $newPlaylistName)
                                .submitLabel(.done)
                                .onSubmit {
                                    createAndAddPlaylist()
                                }

                            Button("Cancel") {
                                withAnimation(.snappy) {
                                    isCreatingNew = false
                                    newPlaylistName = ""
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                            Button("Create") {
                                createAndAddPlaylist()
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .disabled(newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else {
                        Button {
                            Haptics.selection()
                            withAnimation(.snappy) {
                                isCreatingNew = true
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(AuricTheme.appleMusicRed.opacity(0.14))
                                        .frame(width: 46, height: 46)
                                    Image(systemName: "plus")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(AuricTheme.appleMusicRed)
                                }

                                Text("New Playlist...")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                        }
                    }
                }

                // Existing Playlists Section
                Section {
                    if editablePlaylists.isEmpty {
                        Text(searchText.isEmpty ? "No playlists yet. Create one above." : "No matching playlists.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(editablePlaylists) { item in
                            let alreadyContainsTrack = item.tracks.contains(where: { $0.id == track.id })
                            let isSelected = selectedPlaylistIds.contains(item.id)

                            Button {
                                guard let pid = item.playlist.id else { return }
                                if isMultiSelectMode {
                                    guard !alreadyContainsTrack else { return }
                                    Haptics.selection()
                                    if isSelected {
                                        selectedPlaylistIds.remove(pid)
                                    } else {
                                        selectedPlaylistIds.insert(pid)
                                    }
                                } else {
                                    appState.addTrack(track.id, toPlaylist: pid)
                                    dismiss()
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    PlaylistMosaicCoverView(artworkKeys: item.artworkKeys, cornerRadius: 8)
                                        .frame(width: 46, height: 46)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.playlist.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        HStack(spacing: 4) {
                                            Text("\(item.tracks.count) \(item.tracks.count == 1 ? "song" : "songs")")
                                            if alreadyContainsTrack {
                                                Text("· Added")
                                                    .foregroundStyle(AuricTheme.appleMusicRed)
                                                    .fontWeight(.medium)
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    if alreadyContainsTrack {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 19))
                                            .foregroundStyle(AuricTheme.appleMusicRed)
                                    } else if isMultiSelectMode {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 20))
                                            .foregroundStyle(isSelected ? AuricTheme.appleMusicRed : .secondary)
                                    } else {
                                        Image(systemName: "plus.circle")
                                            .font(.system(size: 19))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text("Playlists")
                        Spacer()
                        if editablePlaylists.count > 1 {
                            Button(isMultiSelectMode ? "Single Tap" : "Select Multiple") {
                                Haptics.selection()
                                withAnimation(.snappy) {
                                    isMultiSelectMode.toggle()
                                    selectedPlaylistIds.removeAll()
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .textCase(nil)
                        }
                    }
                }
            }
            .navigationTitle("Add to a Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Find a Playlist")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if isMultiSelectMode {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add (\(selectedPlaylistIds.count))") {
                            appState.addTrack(track.id, toPlaylists: Array(selectedPlaylistIds))
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .disabled(selectedPlaylistIds.isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .auricSheetPresentation()
    }

    private func createAndAddPlaylist() {
        let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = appState.createPlaylist(name: trimmed, details: nil, initialTrackIds: [track.id])
        dismiss()
    }
}
