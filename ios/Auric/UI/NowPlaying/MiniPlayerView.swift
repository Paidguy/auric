import SwiftUI

// MARK: - Native iOS 26/27 Liquid Glass TabView Bottom Accessory Mini Player
// NOTE: .tabViewBottomAccessory supplies the native floating Liquid Glass capsule and morphs
// smoothly between .expanded (above the dock) and .inline (docked beside the minimized tab orb).

#if compiler(>=6.2)
@available(iOS 26.0, *)
struct LiquidGlassMiniPlayerAccessory: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var dragOffset: CGFloat = 0
    @State private var lockedAxis: Axis? = nil

    var body: some View {
        let isInline = (placement == .inline)

        HStack(spacing: isInline ? 8 : 11) {
            HStack(spacing: isInline ? 8 : 10) {
                ArtworkImageView(
                    artworkKey: engine.currentTrack?.artworkKey,
                    cornerRadius: isInline ? 6 : 8,
                    fullResolution: false
                )
                .frame(width: isInline ? 28 : 38, height: isInline ? 28 : 38)
                .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)

                if isInline {
                    Text(engine.currentTrack?.title ?? "Not Playing")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(engine.currentTrack == nil ? .secondary : .primary)
                        .lineLimit(1)
                } else {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(engine.currentTrack?.title ?? "Not Playing")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(engine.currentTrack == nil ? .secondary : .primary)
                            .lineLimit(1)

                        if let artist = engine.currentTrack?.artist, !artist.isEmpty {
                            Text(artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)
            }
            .offset(x: dragOffset)
            .contentShape(Rectangle())
            .onTapGesture {
                guard engine.currentTrack != nil else { return }
                Haptics.lightImpact()
                onExpand()
            }

            Button {
                guard engine.currentTrack != nil else { return }
                Haptics.mediumImpact()
                engine.togglePlayPause()
            } label: {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: isInline ? 16 : 19, weight: .semibold))
                    .foregroundStyle(engine.currentTrack == nil ? .tertiary : .primary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: isInline ? 32 : 36, height: isInline ? 32 : 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
            .disabled(engine.currentTrack == nil)
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

            if !isInline {
                Button {
                    guard engine.currentTrack != nil else { return }
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(engine.currentTrack == nil ? .tertiary : .primary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                .disabled(engine.currentTrack == nil)
                .accessibilityLabel("Next")
            }
        }
        .padding(.leading, isInline ? 8 : 10)
        .padding(.trailing, isInline ? 6 : 8)
        .padding(.vertical, isInline ? 4 : 6)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isInline)
        .simultaneousGesture(
            DragGesture(minimumDistance: 14)
                .onChanged { value in
                    guard engine.currentTrack != nil else { return }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if lockedAxis == nil {
                        if abs(dx) > 12 || abs(dy) > 12 {
                            lockedAxis = abs(dx) > abs(dy) * 1.2 ? .horizontal : .vertical
                        }
                    }
                    if lockedAxis == .horizontal {
                        dragOffset = dx * 0.38
                    }
                }
                .onEnded { value in
                    defer {
                        lockedAxis = nil
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            dragOffset = 0
                        }
                    }
                    guard engine.currentTrack != nil else { return }
                    if lockedAxis == .vertical, value.translation.height < -20 || value.predictedEndTranslation.height < -60 {
                        Haptics.lightImpact()
                        onExpand()
                    } else if lockedAxis == .horizontal {
                        if value.translation.width < -44 || value.predictedEndTranslation.width < -110 {
                            Haptics.lightImpact()
                            engine.skipToNext()
                        } else if value.translation.width > 44 || value.predictedEndTranslation.width > 110 {
                            Haptics.lightImpact()
                            engine.skipToPrevious()
                        }
                    }
                }
        )
    }
}
#endif

// MARK: - iOS 17–25 Floating Capsule Mini Player Fallback

struct MiniPlayerView: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var lockedAxis: Axis? = nil

    var body: some View {
        if let track = engine.currentTrack {
            HStack(spacing: 11) {
                HStack(spacing: 11) {
                    ArtworkImageView(
                        artworkKey: track.artworkKey,
                        cornerRadius: 8,
                        fullResolution: false
                    )
                    .frame(width: 40, height: 40)
                    .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)

                    VStack(alignment: .leading, spacing: 1.5) {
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
                .offset(x: dragOffset)
                .contentShape(Rectangle())
                .onTapGesture {
                    Haptics.lightImpact()
                    onExpand()
                }

                Button {
                    Haptics.mediumImpact()
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                Button {
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                .accessibilityLabel("Next")
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .auricGlassCapsule()
            .simultaneousGesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if lockedAxis == nil {
                            if abs(dx) > 12 || abs(dy) > 12 {
                                lockedAxis = abs(dx) > abs(dy) * 1.2 ? .horizontal : .vertical
                            }
                        }
                        if lockedAxis == .horizontal {
                            dragOffset = dx * 0.38
                        }
                    }
                    .onEnded { value in
                        defer {
                            lockedAxis = nil
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                dragOffset = 0
                            }
                        }
                        if lockedAxis == .vertical, value.translation.height < -22 || value.predictedEndTranslation.height < -65 {
                            Haptics.lightImpact()
                            onExpand()
                        } else if lockedAxis == .horizontal {
                            if value.translation.width < -46 || value.predictedEndTranslation.width < -110 {
                                Haptics.lightImpact()
                                engine.skipToNext()
                            } else if value.translation.width > 46 || value.predictedEndTranslation.width > 110 {
                                Haptics.lightImpact()
                                engine.skipToPrevious()
                            }
                        }
                    }
            )
            .padding(.horizontal, 14)
        }
    }
}
