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
                       let key = await ArtworkCache.shared.storeArtworkData(data) {
                        await MainActor.run {
                            self.customArtworkKey = key
                            self.statusMessage = "Custom artwork selected."
                            Haptics.success()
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
                if let data = try? Data(contentsOf: url) {
                    Task {
                        if let key = await ArtworkCache.shared.storeArtworkData(data) {
                            await MainActor.run {
                                self.customArtworkKey = key
                                self.statusMessage = "Custom artwork imported."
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

    private var editablePlaylists: [PlaylistWithTracks] {
        appState.playlists.filter { !$0.playlist.isSmart }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if isCreatingNew {
                        HStack {
                            TextField("Playlist Name", text: $newPlaylistName)
                            Button("Create") {
                                let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                appState.createPlaylist(name: trimmed, details: nil, initialTrackIds: [track.id])
                                dismiss()
                            }
                            .fontWeight(.semibold)
                            .disabled(newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else {
                        Button {
                            isCreatingNew = true
                        } label: {
                            Label("New Playlist...", systemImage: "plus.circle.fill")
                                .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }
                }

                Section("Playlists") {
                    if editablePlaylists.isEmpty {
                        Text("No playlists yet. Create one above.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(editablePlaylists) { item in
                            Button {
                                if let pid = item.playlist.id {
                                    Haptics.lightImpact()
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
                                        Text("\(item.tracks.count) songs")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .auricSheetPresentation()
    }
}
