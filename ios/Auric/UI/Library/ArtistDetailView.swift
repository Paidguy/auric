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
                    .padding(.horizontal, 20)

                if !artistTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Top Songs")
                            .font(.title2.bold())
                            .padding(.horizontal, 20)

                        VStack(spacing: 0) {
                            ForEach(artistTracks.prefix(6)) { track in
                                TrackRowView(track: track, appState: appState, queueContext: artistTracks)
                                    .padding(.horizontal, 20)
                                Divider()
                                    .padding(.leading, 80)
                            }
                        }
                    }
                }

                if !artistAlbums.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Albums")
                            .font(.title2.bold())
                            .padding(.horizontal, 20)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(artistAlbums) { album in
                                    NavigationLink {
                                        AlbumDetailView(album: album, appState: appState)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                                                .frame(width: 156, height: 156)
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
                                        .frame(width: 156, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 110)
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
                cornerRadius: 68,
                fullResolution: true,
                showShadow: true
            )
            .frame(width: 136, height: 136)

            VStack(spacing: 4) {
                Text(artist.name)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)

                Text("\(artist.albumCount) albums · \(artist.trackCount) songs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                Button {
                    if let first = artistTracks.first(where: { $0.isSupported }) {
                        Haptics.mediumImpact()
                        appState.audioEngine.play(track: first, inQueue: artistTracks)
                    }
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed))
                }
                .buttonStyle(ScaleTouchButtonStyle())

                Button {
                    Haptics.mediumImpact()
                    appState.audioEngine.playShuffled(tracks: artistTracks)
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.headline)
                        .foregroundStyle(AuricTheme.appleMusicRed)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed.opacity(0.14)))
                }
                .buttonStyle(ScaleTouchButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
    }
}
