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
    @State private var yearText: String
    @State private var genre: String
    @State private var customArtworkKey: String?

    @State private var isSearchingArtwork = false
    @State private var candidates: [MusicBrainzLookupCandidate] = []
    @State private var statusMessage: String?

    init(track: EffectiveTrack, appState: AppState) {
        self.track = track
        self.appState = appState
        _title = State(initialValue: track.title)
        _artist = State(initialValue: track.artist)
        _albumArtist = State(initialValue: track.albumArtist)
        _album = State(initialValue: track.album)
        _trackNumberText = State(initialValue: track.trackNumber.map(String.init) ?? "")
        _yearText = State(initialValue: track.year.map(String.init) ?? "")
        _genre = State(initialValue: track.genre ?? "")
        _customArtworkKey = State(initialValue: track.overrideRecord?.customArtworkKey)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ArtworkImageView(artworkKey: customArtworkKey ?? track.artworkKey, cornerRadius: 10)
                            .frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title.isEmpty ? track.title : title)
                                .font(.headline)
                                .lineLimit(1)
                            Text(artist.isEmpty ? track.artist : artist)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(track.qualityBadge)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)

                    Button {
                        lookupArtworkAndTags()
                    } label: {
                        HStack {
                            Label("Find Artwork & Info", systemImage: "sparkles")
                            Spacer()
                            if isSearchingArtwork {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isSearchingArtwork)

                    if let msg = statusMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(candidates) { candidate in
                        Button {
                            applyCandidate(candidate)
                        } label: {
                            HStack(spacing: 12) {
                                if let direct = candidate.directArtworkURL, let artUrl = URL(string: direct) {
                                    AsyncImage(url: artUrl) { phase in
                                        if let img = phase.image {
                                            img.resizable().scaledToFill()
                                        } else {
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(Color.secondary.opacity(0.18))
                                        }
                                    }
                                    .frame(width: 42, height: 42)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                } else {
                                    Image(systemName: "music.note")
                                        .font(.system(size: 16))
                                        .foregroundStyle(AuricTheme.appleMusicRed)
                                        .frame(width: 42, height: 42)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.12)))
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(candidate.artist) · \(candidate.album)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.vertical, 2)
                        }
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
                    LabeledContent("Track #") {
                        TextField("Track", text: $trackNumberText)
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
                    Text("Details")
                } footer: {
                    Text("Changes update your Auric library without modifying original audio files.")
                }

                Section("Audio File") {
                    LabeledContent("Format", value: track.codec)
                    if let bitDepth = track.bitDepth {
                        LabeledContent("Resolution", value: "\(bitDepth)-bit / \(Formatters.formatSampleRate(track.sampleRate))")
                    } else {
                        LabeledContent("Sample Rate", value: Formatters.formatSampleRate(track.sampleRate))
                    }
                    if let kbps = track.bitrateKbps {
                        LabeledContent("Bitrate", value: "\(kbps) kbps")
                    }
                    LabeledContent("Duration", value: Formatters.formatDuration(track.duration))
                    LabeledContent("Size", value: Formatters.formatFileSize(track.raw.fileSize))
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
        }
        .auricSheetPresentation()
    }

    private func lookupArtworkAndTags() {
        isSearchingArtwork = true
        statusMessage = nil
        let qTitle = title.isEmpty ? track.title : title
        let qArtist = artist.isEmpty ? track.artist : artist
        let qAlbum = album.isEmpty ? track.album : album

        Task {
            do {
                let results = try await MusicBrainzService.shared.searchRecordings(
                    title: qTitle,
                    artist: qArtist,
                    album: qAlbum
                )
                await MainActor.run {
                    self.candidates = results
                    self.isSearchingArtwork = false
                    if results.isEmpty {
                        self.statusMessage = "No matching releases found."
                    }
                }
            } catch {
                await MainActor.run {
                    self.isSearchingArtwork = false
                    self.statusMessage = "Unable to search right now."
                }
            }
        }
    }

    private func applyCandidate(_ candidate: MusicBrainzLookupCandidate) {
        title = candidate.title
        artist = candidate.artist
        albumArtist = candidate.artist
        album = candidate.album
        if let y = candidate.year {
            yearText = String(y)
        }
        statusMessage = "Fetching artwork..."

        Task {
            if let direct = candidate.directArtworkURL,
               let url = URL(string: direct),
               let (data, _) = try? await URLSession.shared.data(from: url),
               let key = await ArtworkCache.shared.storeArtworkData(data) {
                await MainActor.run {
                    self.customArtworkKey = key
                    self.statusMessage = "Artwork and info updated."
                    Haptics.success()
                }
            } else if let imgData = await MusicBrainzService.shared.fetchCoverArtFrontImage(releaseMBID: candidate.id),
               let key = await ArtworkCache.shared.storeArtworkData(imgData) {
                await MainActor.run {
                    self.customArtworkKey = key
                    self.statusMessage = "Artwork and info updated."
                    Haptics.success()
                }
            } else {
                await MainActor.run {
                    self.statusMessage = "Song info updated."
                    Haptics.success()
                }
            }
        }
    }

    private func saveOverrides() {
        let overrideRecord = MetadataOverrideRecord(
            trackId: track.id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : title,
            artist: artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : artist,
            albumArtist: albumArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : albumArtist,
            album: album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : album,
            trackNumber: Int(trackNumberText),
            discNumber: track.discNumber,
            year: Int(yearText),
            genre: genre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : genre,
            composer: track.composer,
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
