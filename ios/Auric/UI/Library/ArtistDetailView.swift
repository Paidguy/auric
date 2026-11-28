import SwiftUI

struct ArtistDetailView: View {
    let artist: ArtistRecord
    @Bindable var appState: AppState

    @State private var artistAlbums: [AlbumRecord] = []
    @State private var artistTracks: [EffectiveTrack] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                headerSection

                if !artistTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        AuricSectionHeader("Top Songs")
                            .padding(.horizontal, 20)

                        VStack(spacing: 0) {
                            ForEach(Array(artistTracks.prefix(6).enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(track: track, appState: appState, queueContext: artistTracks)
                                    .padding(.horizontal, 20)
                                if idx + 1 < min(6, artistTracks.count) {
                                    Divider()
                                        .padding(.leading, 80)
                                }
                            }
                        }
                    }
                }

                if !artistAlbums.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        AuricSectionHeader("Albums")
                            .padding(.horizontal, 20)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(artistAlbums) { album in
                                    NavigationLink {
                                        AlbumDetailView(album: album, appState: appState)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                                .frame(width: 158, height: 158)
                                                .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 4)
                                            Text(album.title)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if let y = album.year {
                                                Text(String(y))
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .frame(width: 158, alignment: .leading)
                                    }
                                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.97))
                                }
                            }
                            .scrollTargetLayout()
                            .padding(.horizontal, 20)
                        }
                        .scrollTargetBehavior(.viewAligned)
                    }
                }
            }
            .auricTabBottomClearance()
        }
        .background(alignment: .top) {
            if let key = artist.representativeArtworkKey, !key.isEmpty {
                ArtworkImageView(artworkKey: key, cornerRadius: 0)
                    .frame(height: 360)
                    .blur(radius: 70)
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
        .task {
            let aid = artist.id ?? 0
            artistAlbums = (try? AppDatabase.shared.fetchAlbums(forArtistId: aid, artistName: artist.name)) ?? []
            artistTracks = (try? AppDatabase.shared.fetchTracks(forArtistId: aid, artistName: artist.name)) ?? []
        }
    }

    private var headerSection: some View {
        VStack(spacing: 16) {
            ArtworkImageView(
                artworkKey: artist.representativeArtworkKey,
                cornerRadius: 76,
                fullResolution: true,
                showShadow: true
            )
            .frame(width: 152, height: 152)
            .padding(.top, 14)

            VStack(spacing: 4) {
                Text(artist.name)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Text("\(artist.albumCount) albums · \(artist.trackCount) songs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            AuricPlayShuffleBar(
                onPlay: {
                    if let first = artistTracks.first(where: { $0.isSupported }) {
                        appState.audioEngine.play(track: first, inQueue: artistTracks)
                    }
                },
                onShuffle: {
                    appState.audioEngine.playShuffled(tracks: artistTracks)
                }
            )
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
    }
}
