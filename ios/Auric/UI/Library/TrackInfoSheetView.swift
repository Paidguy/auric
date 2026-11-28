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
    @State private var comment: String
    @State private var customArtworkKey: String?

    @State private var isSearchingMusicBrainz = false
    @State private var mbCandidates: [MusicBrainzLookupCandidate] = []
    @State private var mbStatusMessage: String?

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
        _comment = State(initialValue: track.comment ?? "")
        _customArtworkKey = State(initialValue: track.overrideRecord?.customArtworkKey)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ArtworkImageView(artworkKey: customArtworkKey ?? track.artworkKey, cornerRadius: 10)
                            .frame(width: 64, height: 64)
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
                                .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : AuricTheme.defaultPinkRed)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if appState.musicBrainzOptIn {
                    Section {
                        Button {
                            lookupOnMusicBrainz()
                        } label: {
                            HStack {
                                Label("Lookup on MusicBrainz & Cover Art Archive", systemImage: "globe")
                                Spacer()
                                if isSearchingMusicBrainz {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isSearchingMusicBrainz)

                        if let msg = mbStatusMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        ForEach(mbCandidates) { candidate in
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
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                    } else {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 18))
                                            .foregroundStyle(appState.accentColor.color)
                                            .frame(width: 44, height: 44)
                                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.12)))
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(candidate.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer()
                                            Text(candidate.source)
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                                                .foregroundStyle(appState.accentColor.color)
                                        }

                                        Text(candidate.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)

                                        HStack(spacing: 6) {
                                            Text(candidate.album)
                                            if let y = candidate.year {
                                                Text("• \(String(y))")
                                            }
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.secondary.opacity(0.8))
                                        .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    } header: {
                        Text("Online Metadata & Artwork Lookup")
                    } footer: {
                        Text("Queries Apple iTunes Search & MusicBrainz. Selecting an album applies clean tags and 1400×1400 pristine artwork as non-destructive database overrides.")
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
                    LabeledContent("Composer") {
                        TextField("Composer", text: $composer)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Comment") {
                        TextField("Comment", text: $comment)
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
                    Text("Metadata Overrides (Non-Destructive)")
                } footer: {
                    Text("Edits are saved as SQLite database overrides only and never modify your original audio files on disk.")
                }

                Section("Audio Stream & File Details") {
                    LabeledContent("Codec", value: track.codec)
                    if let bitDepth = track.bitDepth {
                        LabeledContent("Bit Depth", value: "\(bitDepth)-bit")
                    }
                    LabeledContent("Sample Rate", value: Formatters.formatSampleRate(track.sampleRate))
                    LabeledContent("Channels", value: "\(track.channels)")
                    if let kbps = track.bitrateKbps {
                        LabeledContent("Bitrate", value: "\(kbps) kbps")
                    }
                    LabeledContent("Duration", value: Formatters.formatDuration(track.duration))
                    LabeledContent("File Size", value: Formatters.formatFileSize(track.raw.fileSize))
                    if let rgTrack = track.replayGainTrackDb {
                        LabeledContent("ReplayGain (Track)", value: String(format: "%+.2f dB", rgTrack))
                    }
                    if let rgAlbum = track.replayGainAlbumDb {
                        LabeledContent("ReplayGain (Album)", value: String(format: "%+.2f dB", rgAlbum))
                    }
                    if let mbId = track.raw.musicBrainzTrackId {
                        LabeledContent("MusicBrainz ID", value: mbId)
                    }
                    LabeledContent("Play Count", value: "\(track.raw.playCount)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Relative Path")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(track.raw.relativePath)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Track Info")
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
    }

    private func lookupOnMusicBrainz() {
        isSearchingMusicBrainz = true
        mbStatusMessage = nil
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
                    self.mbCandidates = results
                    self.isSearchingMusicBrainz = false
                    if results.isEmpty {
                        self.mbStatusMessage = "No matching MusicBrainz releases found."
                    }
                }
            } catch {
                await MainActor.run {
                    self.isSearchingMusicBrainz = false
                    self.mbStatusMessage = "Lookup failed: \(error.localizedDescription)"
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
        mbStatusMessage = "Fetching high-resolution artwork..."

        Task {
            if let direct = candidate.directArtworkURL,
               let url = URL(string: direct),
               let (data, _) = try? await URLSession.shared.data(from: url),
               let key = await ArtworkCache.shared.storeArtworkData(data) {
                await MainActor.run {
                    self.customArtworkKey = key
                    self.mbStatusMessage = "Applied metadata & high-resolution artwork from \(candidate.source)."
                    Haptics.success()
                }
            } else if let imgData = await MusicBrainzService.shared.fetchCoverArtFrontImage(releaseMBID: candidate.id),
               let key = await ArtworkCache.shared.storeArtworkData(imgData) {
                await MainActor.run {
                    self.customArtworkKey = key
                    self.mbStatusMessage = "Applied tags & Cover Art Archive front cover."
                    Haptics.success()
                }
            } else {
                await MainActor.run {
                    self.mbStatusMessage = "Applied online metadata tags."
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
            discNumber: Int(discNumberText),
            year: Int(yearText),
            genre: genre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : genre,
            composer: composer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : composer,
            comment: comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : comment,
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
                                .foregroundStyle(AuricTheme.defaultPinkRed)
                        }
                    }
                }

                Section("Standard Playlists") {
                    if editablePlaylists.isEmpty {
                        Text("No standard playlists yet. Create one above.")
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
    }
}
