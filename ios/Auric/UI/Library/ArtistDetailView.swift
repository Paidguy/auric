import SwiftUI

struct ArtistDetailView: View {
    let artist: ArtistRecord
    @Bindable var appState: AppState

    @State private var artistAlbums: [AlbumRecord] = []
    @State private var artistTracks: [EffectiveTrack] = []

    private var composers: [String] {
        Array(Set(artistTracks.compactMap { $0.composer }.filter { !$0.isEmpty })).sorted()
    }

    private var genres: [String] {
        Array(Set(artistTracks.compactMap { $0.genre }.filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                headerSection
                    .padding(.horizontal, 20)

                if !artistTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Top Songs")
                            .font(.title3.bold())
                            .padding(.horizontal, 20)

                        ForEach(artistTracks.prefix(6)) { track in
                            TrackRowView(track: track, appState: appState, queueContext: artistTracks)
                                .padding(.horizontal, 20)
                        }
                    }
                }

                if !artistAlbums.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Albums")
                            .font(.title3.bold())
                            .padding(.horizontal, 20)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(artistAlbums) { album in
                                    NavigationLink {
                                        AlbumDetailView(album: album, appState: appState)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                                .frame(width: 150, height: 150)
                                            Text(album.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if let y = album.year {
                                                Text(String(y))
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .frame(width: 150)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }

                if !composers.isEmpty || !genres.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Credits & Tags")
                            .font(.headline)
                        if !genres.isEmpty {
                            Text("Genres: \(genres.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !composers.isEmpty {
                            Text("Composers: \(composers.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auricGlassCard(cornerRadius: 16)
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 100)
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let aid = artist.id ?? 0
            artistAlbums = (try? AppDatabase.shared.fetchAlbums(forArtistId: aid, artistName: artist.name)) ?? []
            artistTracks = (try? AppDatabase.shared.fetchTracks(forArtistId: aid, artistName: artist.name)) ?? []
        }
    }

    private var headerSection: some View {
        HStack(spacing: 18) {
            ArtworkImageView(
                artworkKey: artist.representativeArtworkKey,
                cornerRadius: 48,
                fullResolution: true,
                showShadow: true
            )
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                Text(artist.name)
                    .font(.title2.bold())
                    .lineLimit(2)

                Text("\(artist.albumCount) albums • \(artist.trackCount) songs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button {
                        if let first = artistTracks.first(where: { $0.isSupported }) {
                            appState.audioEngine.play(track: first, inQueue: artistTracks)
                        }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(AuricTheme.defaultPinkRed))
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.audioEngine.playShuffled(tracks: artistTracks)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AuricTheme.defaultPinkRed)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(AuricTheme.defaultPinkRed.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
    }
}
