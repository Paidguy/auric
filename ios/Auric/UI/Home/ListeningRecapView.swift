import SwiftUI

struct ListeningRecapView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    private var topPlayedTracks: [EffectiveTrack] {
        Array(
            appState.tracks
                .filter { $0.raw.playCount > 0 }
                .sorted { $0.raw.playCount > $1.raw.playCount }
                .prefix(10)
        )
    }

    private var topArtistsByPlays: [(name: String, plays: Int, artworkKey: String?)] {
        var counts: [String: (plays: Int, art: String?)] = [:]
        for t in appState.tracks where t.raw.playCount > 0 {
            let current = counts[t.artist] ?? (0, t.artworkKey)
            counts[t.artist] = (current.plays + t.raw.playCount, current.art ?? t.artworkKey)
        }
        return counts.map { ($0.key, $0.value.plays, $0.value.art) }
            .sorted { $0.plays > $1.plays }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    heroSummaryGrid

                    audioQualityBreakdownCard

                    if !topPlayedTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Most Played Songs")
                                .font(.title3.bold())

                            ForEach(Array(topPlayedTracks.enumerated()), id: \.element.id) { index, track in
                                HStack(spacing: 12) {
                                    Text("\(index + 1)")
                                        .font(.headline.monospacedDigit())
                                        .foregroundStyle(AuricTheme.defaultPinkRed)
                                        .frame(width: 24)

                                    TrackRowView(track: track, appState: appState, queueContext: topPlayedTracks)

                                    Text("\(track.raw.playCount) plays")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    if !topArtistsByPlays.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Artists")
                                .font(.title3.bold())

                            ForEach(topArtistsByPlays.prefix(6), id: \.name) { item in
                                HStack(spacing: 14) {
                                    ArtworkImageView(artworkKey: item.artworkKey, cornerRadius: 22)
                                        .frame(width: 44, height: 44)
                                    Text(item.name)
                                        .font(.body.weight(.semibold))
                                    Spacer()
                                    Text("\(item.plays) plays")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Listening Recap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var heroSummaryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            metricCard(
                title: "Listening Time",
                value: "\(appState.listeningStats.totalMinutesListened) min",
                subtitle: "\(appState.listeningStats.totalPlays) completed sessions",
                icon: "clock.fill",
                tint: AuricTheme.defaultPinkRed
            )

            metricCard(
                title: "Bit-Perfect Ratio",
                value: "\(appState.listeningStats.bitPerfectPercentage)%",
                subtitle: "Verified lossless sessions",
                icon: "checkmark.seal.fill",
                tint: AuricTheme.bitPerfectGreen
            )

            metricCard(
                title: "Hi-Res Library",
                value: "\(appState.listeningStats.hiResTrackCount)",
                subtitle: "> 16-bit or > 48 kHz",
                icon: "waveform",
                tint: AuricTheme.hiResGold
            )

            metricCard(
                title: "Lossless Tracks",
                value: "\(appState.listeningStats.losslessTrackCount)",
                subtitle: "FLAC, ALAC, WAV, AIFF",
                icon: "hifispeaker.fill",
                tint: .cyan
            )
        }
    }

    private func metricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title2.bold().monospacedDigit())
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .auricGlassCard(cornerRadius: 18)
    }

    private var audioQualityBreakdownCard: some View {
        let total = max(1, appState.tracks.count)
        let hiResRatio = Double(appState.listeningStats.hiResTrackCount) / Double(total)
        let losslessRatio = Double(appState.listeningStats.losslessTrackCount) / Double(total)

        return VStack(alignment: .leading, spacing: 10) {
            Text("Library Audio Fidelity")
                .font(.headline)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.2))
                    Capsule()
                        .fill(AuricTheme.bitPerfectGreen.opacity(0.75))
                        .frame(width: geo.size.width * losslessRatio)
                    Capsule()
                        .fill(AuricTheme.hiResGold)
                        .frame(width: geo.size.width * hiResRatio)
                }
            }
            .frame(height: 10)

            HStack(spacing: 16) {
                Label("Hi-Res (\(Int((hiResRatio * 100).rounded()))%)", systemImage: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(AuricTheme.hiResGold)
                Label("Lossless (\(Int((losslessRatio * 100).rounded()))%)", systemImage: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(AuricTheme.bitPerfectGreen)
            }
        }
        .padding(16)
        .auricGlassCard(cornerRadius: 18)
    }
}
