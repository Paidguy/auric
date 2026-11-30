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

        for base in candidateBaseNames {
            for ext in videoExtensions {
                let candidate = dir.appendingPathComponent("\(base).\(ext)")
                if fm.fileExists(atPath: candidate.path) {
                    return .video(candidate)
                }
            }
        }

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

// MARK: - Apple Music Style Cover Artwork (Static + Automatic Sidecar Motion)

struct MotionArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    var cornerRadius: CGFloat = 14
    var showShadow: Bool = true
    var ambientShadowColor: Color? = nil
    var isPlaying: Bool = true
    var scalesWhenPaused: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @State private var discoveredAsset: AnimatedArtworkAsset?

    var body: some View {
        ZStack {
            ArtworkImageView(
                artworkKey: artworkKey,
                cornerRadius: cornerRadius,
                fullResolution: true,
                showShadow: false
            )

            if let asset = discoveredAsset, isPlaying && !reduceMotion && animatedArtworkEnabled {
                switch asset {
                case .video(let url):
                    SilentLoopingVideoPlayerView(videoURL: url, isPlaying: isPlaying)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                case .animatedImage(let url):
                    AnimatedCGImageSequenceView(imageURL: url)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
        )
        .shadow(
            color: showShadow ? (ambientShadowColor ?? .black).opacity(isPlaying ? 0.36 : 0.16) : .clear,
            radius: showShadow ? (isPlaying ? 34 : 16) : 0,
            x: 0,
            y: showShadow ? (isPlaying ? 18 : 8) : 0
        )
        .shadow(
            color: showShadow ? Color.black.opacity(isPlaying ? 0.44 : 0.24) : .clear,
            radius: showShadow ? (isPlaying ? 24 : 12) : 0,
            x: 0,
            y: showShadow ? (isPlaying ? 14 : 6) : 0
        )
        .scaleEffect(scalesWhenPaused ? (isPlaying ? 1.0 : 0.81) : 1.0)
        .animation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.74), value: isPlaying)
        .task(id: audioFileURL?.path ?? albumFolderPath ?? artworkKey ?? "") {
            discoveredAsset = await Task.detached(priority: .utility) {
                AnimatedArtworkLocator.findSidecarAsset(
                    audioFileURL: audioFileURL,
                    albumTitle: albumTitle,
                    albumFolderPath: albumFolderPath
                )
            }.value
        }
    }
}

// MARK: - Apple Music Expansive Full-Bleed Progressive-Blur Hero Artwork View

struct AppleMusicImmersiveHeroArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    let palette: ArtworkPalette
    let isPlaying: Bool
    let containerWidth: CGFloat
    let heroHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @State private var loadedImage: UIImage?
    @State private var discoveredAsset: AnimatedArtworkAsset?

    private var displayImage: UIImage? {
        if let loadedImage {
            return loadedImage
        }
        return ArtworkCache.shared.cachedImage(forKey: artworkKey, fullResolution: true)
            ?? ArtworkCache.shared.cachedImage(forKey: artworkKey, fullResolution: false)
    }

    private var isTallArtwork: Bool {
        guard let img = displayImage, img.size.width > 0 else { return false }
        return (img.size.height / img.size.width) >= 1.14
    }

    var body: some View {
        let safeW = max(100, containerWidth)
        let safeH = max(180, heroHeight)
        let topExtension = isTallArtwork ? 0 : max(0, min(64, safeH - safeW))

        ZStack(alignment: .top) {
            if let image = displayImage {
                // 1. Progressive optical depth-of-field blur continuation layer extending into metadata zone
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: safeW, height: safeH + 44)
                    .clipped()
                    .blur(radius: 26)
                    .scaleEffect(1.08)
                    .frame(width: safeW, height: safeH + 44)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.72),
                                .init(color: .black.opacity(0.65), location: 0.88),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // 2. Crisp uncropped primary artwork with soft optical dissolve at bottom (and top status-bar blend for 1:1 covers)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: safeW, height: isTallArtwork ? safeH : min(safeW, safeH))
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: topExtension > 6
                                ? [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black, location: 0.08),
                                    .init(color: .black, location: 0.75),
                                    .init(color: .black.opacity(0.55), location: 0.88),
                                    .init(color: .clear, location: 1.0)
                                ]
                                : [
                                    .init(color: .black, location: 0.0),
                                    .init(color: .black, location: 0.75),
                                    .init(color: .black.opacity(0.55), location: 0.88),
                                    .init(color: .clear, location: 1.0)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .padding(.top, topExtension)
            } else {
                // Expansive atmospheric fallback when track has no embedded/folder cover art
                ZStack {
                    LinearGradient(
                        colors: [
                            palette.primary.opacity(0.58),
                            palette.backgroundTop.opacity(0.85),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    Image(systemName: "music.note")
                        .font(.system(size: 86, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.28))
                        .offset(y: -12)
                }
                .frame(width: safeW, height: safeH)
            }

            // 3. Optional sidecar motion video / animated artwork overlay
            if let asset = discoveredAsset, isPlaying && !reduceMotion && animatedArtworkEnabled {
                Group {
                    switch asset {
                    case .video(let url):
                        SilentLoopingVideoPlayerView(videoURL: url, isPlaying: isPlaying)
                    case .animatedImage(let url):
                        AnimatedCGImageSequenceView(imageURL: url)
                    }
                }
                .frame(width: safeW, height: safeH)
                .clipped()
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 0.75),
                            .init(color: .black.opacity(0.52), location: 0.88),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }

            // 4. Subtle top status-bar legibility gradient so clock, battery, and grabber are always crisp
            LinearGradient(
                colors: [
                    Color.black.opacity(0.22),
                    Color.black.opacity(0.06),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: safeW, height: 84)
        }
        .frame(width: safeW, height: safeH, alignment: .top)
        .task(id: artworkKey ?? "none") {
            guard let key = artworkKey, !key.isEmpty else {
                loadedImage = nil
                return
            }
            let fetched = await ArtworkCache.shared.image(forKey: key, fullResolution: true)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
                loadedImage = fetched
            }
        }
        .task(id: audioFileURL?.path ?? albumFolderPath ?? artworkKey ?? "") {
            discoveredAsset = await Task.detached(priority: .utility) {
                AnimatedArtworkLocator.findSidecarAsset(
                    audioFileURL: audioFileURL,
                    albumTitle: albumTitle,
                    albumFolderPath: albumFolderPath
                )
            }.value
        }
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
