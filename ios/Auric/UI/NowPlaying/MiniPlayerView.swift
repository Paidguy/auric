import SwiftUI

struct MiniPlayerView: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    @State private var dragOffset: CGFloat = 0

    private var progress: Double {
        guard engine.duration > 0 else { return 0 }
        return min(1.0, max(0.0, engine.currentTime / engine.duration))
    }

    var body: some View {
        if let track = engine.currentTrack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    // Tappable main body (Artwork + Title + Artist) to expand Now Playing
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
                            .frame(width: 44, height: 44)
                            .shadow(color: Color.black.opacity(0.18), radius: 4, x: 0, y: 2)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    if engine.signalPath.verification.isBitPerfect {
                                        Circle()
                                            .fill(AuricTheme.bitPerfectGreen)
                                            .frame(width: 6, height: 6)
                                            .accessibilityLabel("Bit-perfect active")
                                    }
                                }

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

                    // Dedicated Play/Pause button with 44x44 touch hit target
                    Button {
                        Haptics.mediumImpact()
                        engine.togglePlayPause()
                    } label: {
                        Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle())
                    .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                    // Dedicated Skip Next button with 44x44 touch hit target
                    Button {
                        Haptics.lightImpact()
                        engine.skipToNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle())
                    .accessibilityLabel("Next Track")
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .padding(.vertical, 6)

                // Sub-pixel miniature playback progress track
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                            .frame(height: 2.5)

                        Capsule()
                            .fill(Color.primary.opacity(0.45))
                            .frame(width: max(0, geo.size.width * progress), height: 2.5)
                    }
                }
                .frame(height: 2.5)
                .padding(.horizontal, 14)
                .padding(.bottom, 3)
            }
            .offset(x: dragOffset)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            // Gesture for swiping left/right to skip and up to expand
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            dragOffset = value.translation.width * 0.4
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
            .padding(.horizontal, 12)
        }
    }
}
