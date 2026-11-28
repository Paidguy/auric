import AVFoundation
import ImageIO
import SwiftUI
import UIKit

enum AnimatedArtworkAsset: Equatable, Sendable {
    case video(URL)
    case animatedImage(URL)
}

enum AnimatedArtworkLocator {
    private static let videoExtensions = ["mp4", "mov", "m4v"]
    private static let animatedImageExtensions = ["gif", "apng", "png"]

    /// Inspects the directory containing `audioFileURL` (or `albumFolderPath`) for sidecar looping video or animated GIF/APNG artwork.
    static func findSidecarAsset(
        audioFileURL: URL?,
        albumTitle: String?,
        albumFolderPath: String?
    ) -> AnimatedArtworkAsset? {
        let directoryURL: URL?
        if let audioFileURL {
            directoryURL = audioFileURL.deletingLastPathComponent()
        } else if let albumFolderPath, !albumFolderPath.isEmpty {
            directoryURL = URL(fileURLWithPath: albumFolderPath)
        } else {
            directoryURL = nil
        }

        guard let dir = directoryURL else { return nil }
        let fm = FileManager.default

        var candidateBaseNames: [String] = []
        if let trackBase = audioFileURL?.deletingPathExtension().lastPathComponent, !trackBase.isEmpty {
            candidateBaseNames.append(trackBase)
        }
        if let albumTitle, !albumTitle.isEmpty {
            candidateBaseNames.append(albumTitle)
        }
        candidateBaseNames.append(contentsOf: ["cover", "animated", "artwork", "front"])

        // 1. Check video sidecars (.mp4, .mov, .m4v)
        for base in candidateBaseNames {
            for ext in videoExtensions {
                let candidate = dir.appendingPathComponent("\(base).\(ext)")
                if fm.fileExists(atPath: candidate.path) {
                    return .video(candidate)
                }
            }
        }

        // 2. Check animated GIF / APNG sidecars
        for base in candidateBaseNames {
            for ext in animatedImageExtensions {
                let candidate = dir.appendingPathComponent("\(base).\(ext)")
                if fm.fileExists(atPath: candidate.path), isMultiFrameImage(at: candidate) {
                    return .animatedImage(candidate)
                }
            }
        }

        return nil
    }

    private static func isMultiFrameImage(at url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
    }
}

// MARK: - Audiophile Realistic Vinyl Record View

struct RealisticVinylDiscView: View {
    let artworkKey: String?
    let isPlaying: Bool
    var size: CGFloat = 260

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying || reduceMotion)) { timeline in
            let angle = isPlaying && !reduceMotion
                ? (timeline.date.timeIntervalSinceReferenceDate * 45.0).truncatingRemainder(dividingBy: 360.0)
                : 0.0

            ZStack {
                // Vinyl outer disc base
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(white: 0.14),
                                Color(white: 0.06),
                                Color(white: 0.02)
                            ],
                            center: .center,
                            startRadius: size * 0.15,
                            endRadius: size * 0.5
                        )
                    )
                    .frame(width: size, height: size)
                    .shadow(color: Color.black.opacity(0.45), radius: 14, x: 4, y: 6)

                // Concentric sound micro-grooves
                ForEach([0.44, 0.41, 0.38, 0.35, 0.32, 0.29, 0.26, 0.23], id: \.self) { factor in
                    Circle()
                        .stroke(Color.white.opacity(0.04), lineWidth: 1.0)
                        .frame(width: size * factor * 2, height: size * factor * 2)
                }

                // Anisotropic dual-cone specular light reflections (rotating with record)
                AngularGradient(
                    gradient: Gradient(colors: [
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.12),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.12),
                        Color.white.opacity(0.0)
                    ]),
                    center: .center
                )
                .clipShape(Circle())
                .frame(width: size, height: size)
                .rotationEffect(.degrees(angle))

                // Center Label with miniature Album Artwork
                ZStack {
                    Circle()
                        .fill(Color(white: 0.12))
                        .frame(width: size * 0.38, height: size * 0.38)

                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: size * 0.19, fullResolution: false, showShadow: false)
                        .frame(width: size * 0.36, height: size * 0.36)
                        .clipShape(Circle())
                        .rotationEffect(.degrees(angle))

                    // Center Spindle Hole
                    Circle()
                        .fill(Color(white: 0.02))
                        .frame(width: size * 0.06, height: size * 0.06)
                        .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                }
            }
        }
    }
}

// MARK: - Interactive Living Animated Cover View (Vinyl / Breathing Shimmer / 3D Touch Parallax)

struct LivingAnimatedCoverView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    let isPlaying: Bool
    let style: ArtworkMotionStyle
    let palette: ArtworkPalette
    var cornerRadius: CGFloat = 18
    var enable3DTouchTilt: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGSize = .zero
    @State private var isTouching: Bool = false
    @State private var discoveredAsset: AnimatedArtworkAsset?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - (style == .livingVinyl ? 64 : 44), geo.size.height)
            let vinylOffset = isPlaying ? side * 0.36 : 0.0

            HStack {
                Spacer()

                if style == .turntablePlatter {
                    ZStack {
                        if isPlaying && !reduceMotion {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [palette.primary.opacity(0.42), palette.secondary.opacity(0.20), .clear],
                                        center: .center,
                                        startRadius: 20,
                                        endRadius: side * 0.65
                                    )
                                )
                                .frame(width: side * 1.12, height: side * 1.12)
                                .blur(radius: 20)
                        }

                        RealisticVinylDiscView(
                            artworkKey: artworkKey,
                            isPlaying: isPlaying,
                            size: side
                        )
                    }
                } else {
                    ZStack {
                        // Ambient breathing glow behind the artwork (in breathing shimmer mode)
                        if style == .breathingShimmer && isPlaying && !reduceMotion {
                            RoundedRectangle(cornerRadius: cornerRadius + 6, style: .continuous)
                                .fill(
                                    RadialGradient(
                                        colors: [palette.primary.opacity(0.48), palette.secondary.opacity(0.24), .clear],
                                        center: .center,
                                        startRadius: 20,
                                        endRadius: side * 0.72
                                    )
                                )
                                .frame(width: side * 1.12, height: side * 1.12)
                                .blur(radius: 24)
                                .scaleEffect(isPlaying ? 1.04 : 0.98)
                                .animation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true), value: isPlaying)
                        }

                        // Living Vinyl Disc (slides out to the right when playing)
                        if style == .livingVinyl {
                            RealisticVinylDiscView(
                                artworkKey: artworkKey,
                                isPlaying: isPlaying,
                                size: side * 0.92
                            )
                            .offset(x: vinylOffset)
                            .animation(.spring(response: 0.58, dampingFraction: 0.76), value: isPlaying)
                        }

                        // Front Album Sleeve / Cover
                        ZStack {
                            // Base Artwork
                            ArtworkImageView(
                                artworkKey: artworkKey,
                                cornerRadius: cornerRadius,
                                fullResolution: true,
                                showShadow: false
                            )

                            // If sidecar video/GIF loop mode is active and asset found
                            if style == .sidecarLoop, let asset = discoveredAsset, isPlaying && !reduceMotion {
                                switch asset {
                                case .video(let url):
                                    SilentLoopingVideoPlayerView(videoURL: url, isPlaying: isPlaying)
                                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                                case .animatedImage(let url):
                                    AnimatedCGImageSequenceView(imageURL: url)
                                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                                }
                            }

                            // Subtle specular light sweep overlay in Breathing Shimmer mode
                            if style == .breathingShimmer && isPlaying && !reduceMotion {
                                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                                    let phase = (timeline.date.timeIntervalSinceReferenceDate * 0.25).truncatingRemainder(dividingBy: 1.0)
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            .clear,
                                            Color.white.opacity(0.08),
                                            Color.white.opacity(0.18),
                                            Color.white.opacity(0.08),
                                            .clear
                                        ]),
                                        startPoint: UnitPoint(x: CGFloat(phase * 2.0 - 0.5), y: 0),
                                        endPoint: UnitPoint(x: CGFloat(phase * 2.0 + 0.5), y: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                                }
                            }
                        }
                        .frame(width: side, height: side)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
                        )
                        .shadow(color: Color.black.opacity(0.42), radius: 24, x: 0, y: 12)
                        // Dynamic 3D Touch Parallax
                        .rotation3DEffect(
                            .degrees(enable3DTouchTilt ? Double(dragOffset.width / 14) : 0),
                            axis: (x: 0.0, y: 1.0, z: 0.0)
                        )
                        .rotation3DEffect(
                            .degrees(enable3DTouchTilt ? Double(-dragOffset.height / 14) : 0),
                            axis: (x: 1.0, y: 0.0, z: 0.0)
                        )
                        .scaleEffect(isTouching ? 0.96 : (isPlaying ? 1.0 : 0.92))
                        .animation(.spring(response: 0.38, dampingFraction: 0.76), value: isTouching)
                        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: isPlaying)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { gesture in
                                    guard enable3DTouchTilt else { return }
                                    isTouching = true
                                    dragOffset = gesture.translation
                                }
                                .onEnded { _ in
                                    guard enable3DTouchTilt else { return }
                                    Haptics.lightImpact()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.68)) {
                                        dragOffset = .zero
                                        isTouching = false
                                    }
                                }
                        )
                    }
                    .offset(x: style == .livingVinyl ? -side * 0.16 : 0)
                }

                Spacer()
            }
        }
        .frame(maxHeight: 330)
        .task(id: "\(audioFileURL?.path ?? "")_\(style.rawValue)") {
            if style == .sidecarLoop {
                discoveredAsset = await Task.detached(priority: .utility) {
                    AnimatedArtworkLocator.findSidecarAsset(
                        audioFileURL: audioFileURL,
                        albumTitle: albumTitle,
                        albumFolderPath: albumFolderPath
                    )
                }.value
            } else {
                discoveredAsset = nil
            }
        }
    }
}

// MARK: - Legacy MotionArtworkView Wrapper for Backward Compatibility

struct MotionArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    var cornerRadius: CGFloat = 18
    var showShadow: Bool = true
    var allowAnimation: Bool = true

    var body: some View {
        LivingAnimatedCoverView(
            artworkKey: artworkKey,
            audioFileURL: audioFileURL,
            albumTitle: albumTitle,
            albumFolderPath: albumFolderPath,
            isPlaying: allowAnimation,
            style: allowAnimation ? .breathingShimmer : .staticClassic,
            palette: .defaultAuric,
            cornerRadius: cornerRadius
        )
    }
}

// MARK: - Audio-Stripped AVPlayerLooper + AVPlayerLayer UIViewRepresentable

struct SilentLoopingVideoPlayerView: UIViewRepresentable {
    let videoURL: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> LoopingPlayerContainerView {
        let view = LoopingPlayerContainerView()
        view.configure(with: videoURL, shouldPlay: isPlaying)
        return view
    }

    func updateUIView(_ uiView: LoopingPlayerContainerView, context: Context) {
        uiView.updatePlayback(with: videoURL, shouldPlay: isPlaying)
    }
}

final class LoopingPlayerContainerView: UIView {
    private let playerLayer = AVPlayerLayer()
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var currentURL: URL?
    private var loadTask: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    func configure(with url: URL, shouldPlay: Bool) {
        updatePlayback(with: url, shouldPlay: shouldPlay)
    }

    func updatePlayback(with url: URL, shouldPlay: Bool) {
        if currentURL != url {
            currentURL = url
            loadVideoOnlyComposition(from: url, autoPlay: shouldPlay)
        } else {
            if shouldPlay {
                queuePlayer?.play()
            } else {
                queuePlayer?.pause()
            }
        }
    }

    private func loadVideoOnlyComposition(from url: URL, autoPlay: Bool) {
        loadTask?.cancel()
        queuePlayer?.pause()
        playerLooper?.disableLooping()

        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let asset = AVURLAsset(url: url)
            do {
                let videoTracks = try await asset.loadTracks(withMediaType: .video)
                guard let firstVideoTrack = videoTracks.first, !Task.isCancelled else { return }
                let duration = try await asset.load(.duration)
                let naturalTransform = (try? await firstVideoTrack.load(.preferredTransform)) ?? .identity

                // Build an AVMutableComposition containing ONLY the video track so it never touches AVAudioSession
                let composition = AVMutableComposition()
                guard let compVideoTrack = composition.addMutableTrack(
                    withMediaType: .video,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                ) else { return }

                try compVideoTrack.insertTimeRange(
                    CMTimeRange(start: .zero, duration: duration),
                    of: firstVideoTrack,
                    at: .zero
                )
                compVideoTrack.preferredTransform = naturalTransform

                let templateItem = AVPlayerItem(asset: composition)
                let qPlayer = AVQueuePlayer()
                qPlayer.isMuted = true
                qPlayer.preventsDisplaySleepDuringVideoPlayback = false
                let looper = AVPlayerLooper(player: qPlayer, templateItem: templateItem)

                self.queuePlayer = qPlayer
                self.playerLooper = looper
                self.playerLayer.player = qPlayer

                if autoPlay {
                    qPlayer.play()
                }
            } catch {
                AppLogger.artwork.debug("Could not build silent video composition for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    deinit {
        loadTask?.cancel()
        queuePlayer?.pause()
    }
}

// MARK: - Animated GIF / APNG View via UIImageView

struct AnimatedCGImageSequenceView: UIViewRepresentable {
    let imageURL: URL

    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        if let animated = Self.loadAnimatedImage(from: imageURL) {
            imageView.image = animated
        }
        return imageView
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {}

    private static func loadAnimatedImage(from url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }

        var frames: [UIImage] = []
        var totalDuration: TimeInterval = 0
        let strideStep = max(1, count / 48)

        for i in stride(from: 0, to: count, by: strideStep) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 640
            ]
            if let cgImg = CGImageSourceCreateThumbnailAtIndex(source, i, options as CFDictionary) {
                frames.append(UIImage(cgImage: cgImg))
                totalDuration += 0.08 * Double(strideStep)
            }
        }

        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: max(0.8, totalDuration))
    }
}
