import SwiftUI

// MARK: - Isolated 30Hz Mini Player Progress Line (Prevents Parent Re-Evaluation)

private struct MiniPlayerProgressLine: View {
    let engine: AudioPlayerEngine

    private var progress: Double {
        guard engine.duration > 0 else { return 0 }
        return min(1.0, max(0.0, engine.currentTime / engine.duration))
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: w, height: 2)

                Capsule()
                    .fill(engine.signalPath.verification.isBitPerfect ? AuricTheme.bitPerfectGreen.opacity(0.85) : AuricTheme.appleMusicRed.opacity(0.88))
                    .frame(width: max(0, w * progress), height: 2)
            }
        }
        .frame(height: 2)
        .allowsHitTesting(false)
    }
}

private struct MiniPlayerContextMenuItems: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    var body: some View {
        Button {
            onExpand()
        } label: {
            Label("Open Now Playing", systemImage: "chevron.up.circle")
        }

        Divider()

        Button {
            engine.togglePlayPause()
        } label: {
            Label(engine.isPlaying ? "Pause" : "Play", systemImage: engine.isPlaying ? "pause.fill" : "play.fill")
        }

        Button {
            engine.skipToNext()
        } label: {
            Label("Next Track", systemImage: "forward.fill")
        }

        Button {
            engine.skipToPrevious()
        } label: {
            Label("Previous Track", systemImage: "backward.fill")
        }

        Divider()

        Button {
            engine.toggleShuffle()
        } label: {
            Label(engine.isShuffleEnabled ? "Shuffle On" : "Turn On Shuffle", systemImage: "shuffle")
        }

        Button {
            engine.cycleRepeatMode()
        } label: {
            Label("Repeat: \(engine.repeatMode.label)", systemImage: engine.repeatMode.systemImage)
        }

        Button {
            engine.bitPerfectMode.toggle()
        } label: {
            Label(
                engine.bitPerfectMode ? "Bit-Perfect Mode: On" : "Bit-Perfect Mode: Off",
                systemImage: engine.bitPerfectMode ? "checkmark.seal.fill" : "waveform.path.ecg"
            )
        }

        if engine.queue.count > 1 {
            Divider()
            Button(role: .destructive) {
                engine.clearUpNext()
            } label: {
                Label("Clear Up Next", systemImage: "text.badge.minus")
            }
        }
    }
}

// MARK: - Native iOS 26/27 Liquid Glass TabView Bottom Accessory Mini Player
// NOTE: .tabViewBottomAccessory supplies the native floating Liquid Glass capsule and morphs
// smoothly between .expanded (above the dock) and .inline (docked beside the minimized tab orb).

#if compiler(>=6.2)
@available(iOS 26.0, *)
struct LiquidGlassMiniPlayerAccessory: View {
    let engine: AudioPlayerEngine
    let onExpand: () -> Void

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @AppStorage("auric.showSkipForwardInMiniPlayer") private var showSkipForwardInMiniPlayer: Bool = true
    @AppStorage("auric.miniPlayerStyle") private var miniPlayerStyleRaw: String = MiniPlayerStyleOption.compact.rawValue
    @State private var dragOffset: CGFloat = 0
    @State private var lockedAxis: Axis? = nil

    private var isProminentStyle: Bool {
        miniPlayerStyleRaw == MiniPlayerStyleOption.prominentArtwork.rawValue
    }

    var body: some View {
        let isInline = (placement == .inline)
        let coverSize: CGFloat = isInline ? 28 : (isProminentStyle ? 44 : 38)

        HStack(spacing: isInline ? 6 : 8) {
            Button {
                guard engine.currentTrack != nil else { return }
                Haptics.lightImpact()
                onExpand()
            } label: {
                HStack(spacing: isInline ? 8 : 10) {
                    ArtworkImageView(
                        artworkKey: engine.currentTrack?.artworkKey,
                        cornerRadius: isInline ? 6 : (isProminentStyle ? 10 : 8),
                        fullResolution: false
                    )
                    .frame(width: coverSize, height: coverSize)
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
                                HStack(spacing: 5) {
                                    if engine.signalPath.verification.isBitPerfect {
                                        Circle()
                                            .fill(AuricTheme.bitPerfectGreen)
                                            .frame(width: 5, height: 5)
                                    }
                                    Text(artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }

                    Spacer(minLength: 4)
                }
                .offset(x: dragOffset)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(engine.currentTrack == nil)

            Button {
                guard engine.currentTrack != nil else { return }
                Haptics.mediumImpact()
                engine.togglePlayPause()
            } label: {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: isInline ? 16 : 19, weight: .semibold))
                    .foregroundStyle(engine.currentTrack == nil ? .tertiary : .primary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: isInline ? 36 : 42, height: isInline ? 36 : 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
            .disabled(engine.currentTrack == nil)
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

            if !isInline && showSkipForwardInMiniPlayer {
                Button {
                    guard engine.currentTrack != nil else { return }
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(engine.currentTrack == nil ? .tertiary : .primary)
                        .frame(width: 42, height: 42)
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
        .overlay(alignment: .bottom) {
            if !isInline && engine.currentTrack != nil {
                MiniPlayerProgressLine(engine: engine)
                    .padding(.horizontal, 14)
            }
        }
        .contextMenu {
            if engine.currentTrack != nil {
                MiniPlayerContextMenuItems(engine: engine, onExpand: onExpand)
            }
        }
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

    @AppStorage("auric.showSkipForwardInMiniPlayer") private var showSkipForwardInMiniPlayer: Bool = true
    @AppStorage("auric.miniPlayerStyle") private var miniPlayerStyleRaw: String = MiniPlayerStyleOption.compact.rawValue
    @State private var dragOffset: CGFloat = 0
    @State private var lockedAxis: Axis? = nil

    private var isProminentStyle: Bool {
        miniPlayerStyleRaw == MiniPlayerStyleOption.prominentArtwork.rawValue
    }

    var body: some View {
        let coverSize: CGFloat = isProminentStyle ? 46 : 40
        if let track = engine.currentTrack {
            HStack(spacing: 6) {
                Button {
                    Haptics.lightImpact()
                    onExpand()
                } label: {
                    HStack(spacing: 11) {
                        ArtworkImageView(
                            artworkKey: track.artworkKey,
                            cornerRadius: isProminentStyle ? 10 : 8,
                            fullResolution: false
                        )
                        .frame(width: coverSize, height: coverSize)
                        .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            HStack(spacing: 5) {
                                if engine.signalPath.verification.isBitPerfect {
                                    Circle()
                                        .fill(AuricTheme.bitPerfectGreen)
                                        .frame(width: 5, height: 5)
                                }
                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)
                    }
                    .offset(x: dragOffset)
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
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                if showSkipForwardInMiniPlayer {
                    Button {
                        Haptics.lightImpact()
                        engine.skipToNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 42, height: 42)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                    .accessibilityLabel("Next")
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
                MiniPlayerProgressLine(engine: engine)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 1.5)
            }
            .auricGlassCapsule()
            .contextMenu {
                MiniPlayerContextMenuItems(engine: engine, onExpand: onExpand)
            }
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

