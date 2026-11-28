import SwiftUI

struct MiniPlayerView: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        if let track = engine.currentTrack {
            HStack(spacing: 12) {
                Button {
                    Haptics.lightImpact()
                    onExpand()
                } label: {
                    HStack(spacing: 12) {
                        ArtworkImageView(
                            artworkKey: track.artworkKey,
                            cornerRadius: 8,
                            fullResolution: false
                        )
                        .frame(width: 40, height: 40)
                        .shadow(color: Color.black.opacity(0.14), radius: 4, x: 0, y: 2)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text(track.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.mediumImpact()
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle())
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                Button {
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle())
                .accessibilityLabel("Next")
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .auricGlassCapsule()
            .offset(x: dragOffset)
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            dragOffset = value.translation.width * 0.35
                        }
                    }
                    .onEnded { value in
                        if value.translation.height < -32 {
                            onExpand()
                        } else if value.translation.width < -50 {
                            Haptics.lightImpact()
                            engine.skipToNext()
                        } else if value.translation.width > 50 {
                            Haptics.lightImpact()
                            engine.skipToPrevious()
                        }
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
            )
            .padding(.horizontal, 14)
        }
    }
}
