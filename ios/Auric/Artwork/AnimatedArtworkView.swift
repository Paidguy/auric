import AVFoundation
import ImageIO
import SwiftUI
import UIKit

enum AnimatedArtworkAsset: Equatable, Sendable {
    case video(URL)
    case remoteHLS(URL, isTall: Bool)
    case animatedImage(URL)

    var isTallStream: Bool {
        if case .remoteHLS(_, let isTall) = self {
            return isTall
        }
        return false
    }
}

// MARK: - Animated Artwork Provider Protocol & m8tec Apple Music HLS Service

struct AnimatedArtworkStreamSet: Equatable, Sendable {
    let squareHLSURL: URL?
    let tallHLSURL: URL?
    let artist: String
    let album: String

    func preferredURL(preferTall: Bool) -> URL? {
        if preferTall {
            return tallHLSURL ?? squareHLSURL
        }
        return squareHLSURL ?? tallHLSURL
    }
}

protocol AnimatedArtworkProviding: Sendable {
    func resolveAnimatedArtwork(
        artist: String?,
        album: String?,
        trackTitle: String?,
        preferTall: Bool
    ) async -> URL?
}

/// Service isolating the `m8tec/apple-music-animated-artworks` public API (`https://artwork.m8tec.top/api/v1/artwork/search`)
/// with persistent SQLite caching (`animated_artwork_cache`), negative lookup TTL (7 days), and in-memory deduplication.
actor AnimatedArtworkService: AnimatedArtworkProviding {
    static let shared = AnimatedArtworkService()

    private let database: AppDatabase
    private let session: URLSession
    private var memoryCache: [String: AnimatedArtworkCacheRecord] = [:]
    private var inFlightTasks: [String: Task<AnimatedArtworkCacheRecord?, Never>] = [:]
    private let negativeCacheTTL: TimeInterval = 7 * 24 * 3600

    private struct M8TecArtworkResponse: Decodable {
        let url: String?
        let url_tall: String?
        let artist: String?
        let album: String?
        let isCached: Bool?
    }

    init(database: AppDatabase = .shared) {
        self.database = database
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 14
        config.httpAdditionalHeaders = [
            "User-Agent": "AuricHiFiPlayer/1.0 (iOS; Native Lossless Audio Player)",
            "Accept": "application/json"
        ]
        self.session = URLSession(configuration: config)
    }

    static func normalizedLookupKey(artist: String, album: String) -> String {
        let normArtist = cleanSearchMetadata(artist).lowercased()
        let normAlbum = cleanSearchMetadata(album).lowercased()
        return "\(normArtist)::\(normAlbum)"
    }

    static func cleanSearchMetadata(_ raw: String) -> String {
        var result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"\s*[\(\[](?:deluxe|remaster(?:ed)?|expanded|anniversary|bonus[^)\]]*|special\s+edition|explicit|clean|\d{4}\s+remaster[^)\]]*)[\)\]]"#,
            #"\s*-\s*(?:single|ep|deluxe\s+edition|remastered.*)$"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..<result.endIndex, in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isValidQueryValue(_ value: String?) -> Bool {
        guard let v = value?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else {
            return false
        }
        let lower = v.lowercased()
        return lower != "unknown artist"
            && lower != "unknown album"
            && lower != "various artists"
            && lower != "untitled"
    }

    func resolveAnimatedArtwork(
        artist: String?,
        album: String?,
        trackTitle: String?,
        preferTall: Bool
    ) async -> URL? {
        await resolveAnimatedStream(
            artist: artist,
            album: album,
            trackTitle: trackTitle,
            preferTall: preferTall
        )?.url
    }

    func resolveAnimatedStream(
        artist: String?,
        album: String?,
        trackTitle: String?,
        preferTall: Bool
    ) async -> (url: URL, isTall: Bool)? {
        guard Self.isValidQueryValue(artist),
              Self.isValidQueryValue(album),
              let rawArtist = artist?.trimmingCharacters(in: .whitespacesAndNewlines),
              let rawAlbum = album?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }

        let cleanedArtist = Self.cleanSearchMetadata(rawArtist)
        let cleanedAlbum = Self.cleanSearchMetadata(rawAlbum)
        guard !cleanedArtist.isEmpty, !cleanedAlbum.isEmpty else { return nil }

        let key = Self.normalizedLookupKey(artist: cleanedArtist, album: cleanedAlbum)

        // 1. Check in-memory cache
        if let cached = memoryCache[key] {
            if cached.isNegativeCache {
                if Date().timeIntervalSince(cached.updatedAt) < negativeCacheTTL {
                    return nil
                }
            } else {
                return selectPreferredStream(from: cached, preferTall: preferTall)
            }
        }

        // 2. Check persistent SQLite cache
        if let dbCached = try? database.fetchAnimatedArtworkCache(lookupKey: key) {
            memoryCache[key] = dbCached
            if dbCached.isNegativeCache {
                if Date().timeIntervalSince(dbCached.updatedAt) < negativeCacheTTL {
                    return nil
                }
            } else if let stream = selectPreferredStream(from: dbCached, preferTall: preferTall) {
                return stream
            }
        }

        // 3. Coalesce concurrent requests for the same (artist, album)
        if let existingTask = inFlightTasks[key] {
            guard let record = await existingTask.value else { return nil }
            return selectPreferredStream(from: record, preferTall: preferTall)
        }

        let fetchTask = Task<AnimatedArtworkCacheRecord?, Never> {
            await self.queryRemoteM8TecAPI(
                lookupKey: key,
                artist: cleanedArtist,
                album: cleanedAlbum,
                trackTitle: trackTitle
            )
        }
        inFlightTasks[key] = fetchTask
        let fetchedRecord = await fetchTask.value
        inFlightTasks[key] = nil

        if let fetchedRecord {
            memoryCache[key] = fetchedRecord
            return selectPreferredStream(from: fetchedRecord, preferTall: preferTall)
        }
        return nil
    }

    private func selectPreferredStream(from record: AnimatedArtworkCacheRecord, preferTall: Bool) -> (url: URL, isTall: Bool)? {
        if preferTall {
            if let tallStr = record.tallHLSURL, !tallStr.isEmpty, let url = URL(string: tallStr) {
                return (url, true)
            }
            if let sqStr = record.squareHLSURL, !sqStr.isEmpty, let url = URL(string: sqStr) {
                return (url, false)
            }
        } else {
            if let sqStr = record.squareHLSURL, !sqStr.isEmpty, let url = URL(string: sqStr) {
                return (url, false)
            }
            if let tallStr = record.tallHLSURL, !tallStr.isEmpty, let url = URL(string: tallStr) {
                return (url, true)
            }
        }
        return nil
    }

    private func queryRemoteM8TecAPI(
        lookupKey: String,
        artist: String,
        album: String,
        trackTitle: String?
    ) async -> AnimatedArtworkCacheRecord? {
        guard var components = URLComponents(string: "https://artwork.m8tec.top/api/v1/artwork/search") else {
            return nil
        }

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "artist", value: artist),
            URLQueryItem(name: "album", value: album)
        ]
        if let title = trackTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            queryItems.append(URLQueryItem(name: "title", value: Self.cleanSearchMetadata(title)))
        }
        components.queryItems = queryItems

        guard let requestURL = components.url else { return nil }

        do {
            let (data, response) = try await session.data(from: requestURL)
            guard let http = response as? HTTPURLResponse else { return nil }

            if http.statusCode == 404 {
                let negativeRecord = AnimatedArtworkCacheRecord(
                    lookupKey: lookupKey,
                    artist: artist,
                    album: album,
                    squareHLSURL: nil,
                    tallHLSURL: nil,
                    isNegativeCache: true,
                    updatedAt: Date()
                )
                try? database.saveAnimatedArtworkCache(negativeRecord)
                return negativeRecord
            }

            guard (200...299).contains(http.statusCode) else {
                return nil
            }

            let decoded = try JSONDecoder().decode(M8TecArtworkResponse.self, from: data)
            let squareURL = decoded.url?.trimmingCharacters(in: .whitespacesAndNewlines)
            let tallURL = decoded.url_tall?.trimmingCharacters(in: .whitespacesAndNewlines)

            let hasValidStream = (squareURL?.isEmpty == false) || (tallURL?.isEmpty == false)
            let record = AnimatedArtworkCacheRecord(
                lookupKey: lookupKey,
                artist: decoded.artist ?? artist,
                album: decoded.album ?? album,
                squareHLSURL: (squareURL?.isEmpty == false) ? squareURL : nil,
                tallHLSURL: (tallURL?.isEmpty == false) ? tallURL : nil,
                isNegativeCache: !hasValidStream,
                updatedAt: Date()
            )
            try? database.saveAnimatedArtworkCache(record)
            return record
        } catch {
            AppLogger.artwork.debug("Animated artwork lookup skipped for \(artist, privacy: .public) - \(album, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func clearMemoryCache() {
        memoryCache.removeAll()
    }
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

    /// Resolves animated artwork in layered order:
    /// 1. Local sidecar looping video or animated image in the track/album folder
    /// 2. Cached or live Apple Music HLS animated artwork stream (`m8tec` API) when enabled
    static func resolveAsset(
        audioFileURL: URL?,
        artistName: String?,
        albumTitle: String?,
        trackTitle: String?,
        albumFolderPath: String?,
        preferTall: Bool,
        hasCustomUserArtwork: Bool = false
    ) async -> AnimatedArtworkAsset? {
        let isEnabled = (UserDefaults.standard.object(forKey: "auric.animatedArtworkEnabled") as? Bool) ?? true
        let modeRaw = UserDefaults.standard.string(forKey: "auric.animatedArtworkSourceMode") ?? AnimatedArtworkSourceMode.all.rawValue
        let sourceMode = AnimatedArtworkSourceMode(rawValue: modeRaw) ?? .all

        guard isEnabled, sourceMode != .off else {
            return nil
        }

        if let local = findSidecarAsset(
            audioFileURL: audioFileURL,
            albumTitle: albumTitle,
            albumFolderPath: albumFolderPath
        ) {
            return local
        }

        // If user explicitly set a custom photo cover on this track, do not override it with remote album motion
        guard sourceMode == .all, !hasCustomUserArtwork else {
            return nil
        }

        if let remoteStream = await AnimatedArtworkService.shared.resolveAnimatedStream(
            artist: artistName,
            album: albumTitle,
            trackTitle: trackTitle,
            preferTall: preferTall
        ) {
            return .remoteHLS(remoteStream.url, isTall: remoteStream.isTall)
        }

        return nil
    }

    private static func isMultiFrameImage(at url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
    }
}

// MARK: - Unified Static + Animated Artwork Rendering Pipeline
// Both static artwork (UIImageView) and animated artwork (AVPlayerLayer-backed UIView / Animated UIImageView)
// live inside the exact same UIKit container view and share identical layout bounds, aspect-fill math, and lifecycle.

enum UnifiedArtworkPresentationMode: Equatable {
    case fullBleedPoster
    case squareCover
}

struct UnifiedArtworkSurfaceView: UIViewRepresentable {
    let staticImage: UIImage?
    let animatedAsset: AnimatedArtworkAsset?
    let isPlaying: Bool
    let isMotionAllowed: Bool
    let presentationMode: UnifiedArtworkPresentationMode
    var safeTopInset: CGFloat = 54
    let trackIdentity: String

    func makeUIView(context: Context) -> ArtworkStageContainerView {
        let view = ArtworkStageContainerView()
        view.update(
            staticImage: staticImage,
            animatedAsset: animatedAsset,
            isPlaying: isPlaying,
            isMotionAllowed: isMotionAllowed,
            presentationMode: presentationMode,
            safeTopInset: safeTopInset,
            trackIdentity: trackIdentity
        )
        return view
    }

    func updateUIView(_ uiView: ArtworkStageContainerView, context: Context) {
        uiView.update(
            staticImage: staticImage,
            animatedAsset: animatedAsset,
            isPlaying: isPlaying,
            isMotionAllowed: isMotionAllowed,
            presentationMode: presentationMode,
            safeTopInset: safeTopInset,
            trackIdentity: trackIdentity
        )
    }

    static func dismantleUIView(_ uiView: ArtworkStageContainerView, coordinator: ()) {
        uiView.teardownAll()
    }
}

/// CoreAnimation `AVPlayerLayer`-backed view so the video layer IS the view's backing layer.
/// Eliminates all sublayer frame desynchronization, implicit bounds animations, and layout jumps.
final class PlayerLayerBackedView: UIView {
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        layer.masksToBounds = true
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.masksToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class ArtworkStageContainerView: UIView {
    private let ambientBackdropImageView = UIImageView()
    private let blurEffectView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let stageContentView = UIView()
    private let primaryStaticImageView = UIImageView()
    private let videoPlayerView = PlayerLayerBackedView()
    private let animatedSequenceImageView = UIImageView()
    private let stageEdgeMaskLayer = CAGradientLayer()

    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var readyObservation: NSKeyValueObservation?
    private var presentationSizeObservation: NSKeyValueObservation?
    private var loadTask: Task<Void, Never>?

    private var currentTrackIdentity: String = ""
    private var currentAsset: AnimatedArtworkAsset?
    private var currentPresentationMode: UnifiedArtworkPresentationMode = .squareCover
    private var currentSafeTopInset: CGFloat = 54
    private var activeVideoPresentationSize: CGSize = .zero
    private var desiredPlayingState: Bool = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        layer.masksToBounds = true

        ambientBackdropImageView.contentMode = .scaleAspectFill
        ambientBackdropImageView.clipsToBounds = true
        ambientBackdropImageView.isHidden = true
        addSubview(ambientBackdropImageView)

        blurEffectView.alpha = 0.88
        blurEffectView.isHidden = true
        addSubview(blurEffectView)

        stageContentView.backgroundColor = .clear
        stageContentView.clipsToBounds = true
        stageContentView.layer.masksToBounds = true
        addSubview(stageContentView)

        primaryStaticImageView.contentMode = .scaleAspectFill
        primaryStaticImageView.clipsToBounds = true
        stageContentView.addSubview(primaryStaticImageView)

        videoPlayerView.alpha = 0
        stageContentView.addSubview(videoPlayerView)

        animatedSequenceImageView.contentMode = .scaleAspectFill
        animatedSequenceImageView.clipsToBounds = true
        animatedSequenceImageView.alpha = 0
        stageContentView.addSubview(animatedSequenceImageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        guard b.width > 1, b.height > 1 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        ambientBackdropImageView.frame = b
        blurEffectView.frame = b

        let layoutSpec = computeUnifiedStageLayout(in: b)
        stageContentView.frame = layoutSpec.stageFrame
        let contentBounds = stageContentView.bounds

        // Static image framing inside stageContentView (with upper-third portrait bias when tall portrait fills a square card)
        primaryStaticImageView.frame = computeInnerStaticFrame(
            imageSize: primaryStaticImageView.image?.size,
            in: contentBounds
        )

        // Animated layers live in the exact same stageContentView coordinate system
        videoPlayerView.frame = contentBounds
        animatedSequenceImageView.frame = contentBounds

        if layoutSpec.usesVerticalEdgeFeather {
            stageEdgeMaskLayer.frame = contentBounds
            stageEdgeMaskLayer.colors = [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(0.72).cgColor,
                UIColor.black.cgColor,
                UIColor.black.cgColor,
                UIColor.black.withAlphaComponent(0.75).cgColor,
                UIColor.clear.cgColor
            ]
            stageEdgeMaskLayer.locations = [0.0, 0.045, 0.10, 0.86, 0.94, 1.0]
            stageEdgeMaskLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            stageEdgeMaskLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
            stageContentView.layer.mask = stageEdgeMaskLayer
        } else {
            stageContentView.layer.mask = nil
        }

        CATransaction.commit()
    }

    private struct StageLayoutSpec {
        let stageFrame: CGRect
        let usesVerticalEdgeFeather: Bool
    }

    /// Resolves the effective aspect ratio (`width / height`) of whichever media is currently visible on stage.
    /// Ensures both static covers and animated HLS/local videos use identical aspect-aware framing.
    private func effectiveVisualAspectRatio() -> CGFloat {
        if videoPlayerView.alpha > 0.05 || (currentAsset != nil && desiredPlayingState) {
            if activeVideoPresentationSize.width > 1, activeVideoPresentationSize.height > 1 {
                return activeVideoPresentationSize.width / activeVideoPresentationSize.height
            }
            if let asset = currentAsset {
                if asset.isTallStream {
                    return 0.75 // Native Apple Music 3:4 tall motion stream
                }
            }
        }
        if let animImg = animatedSequenceImageView.image, animatedSequenceImageView.alpha > 0.05,
           animImg.size.width > 1, animImg.size.height > 1 {
            return animImg.size.width / animImg.size.height
        }
        if let imgSize = primaryStaticImageView.image?.size, imgSize.width > 1, imgSize.height > 1 {
            return imgSize.width / imgSize.height
        }
        if currentAsset?.isTallStream == true {
            return 0.75
        }
        return 1.0
    }

    /// Computes unified stage framing for `.squareCover` and `.fullBleedPoster`:
    /// - In `.squareCover`: fills the exact `W × H` card bounds with zero overflow.
    /// - In `.fullBleedPoster`:
    ///   - Tall portrait assets (`aspect < 0.88`, e.g., 3:4 Apple Music motion cover or portrait poster) fill the entire `W × H` stage from `y = 0`.
    ///   - Square (`0.88 ... 1.15`) and landscape (`> 1.15`) assets span 100% of the screen width (`W`) without horizontal cropping,
    ///     positioned cleanly below the top status bar / grabber over a full-bleed blurred artwork extension so edges never cut off cover typography or heads.
    private func computeUnifiedStageLayout(in containerBounds: CGRect) -> StageLayoutSpec {
        let W = containerBounds.width
        let H = containerBounds.height

        if currentPresentationMode == .squareCover {
            ambientBackdropImageView.isHidden = true
            blurEffectView.isHidden = true
            return StageLayoutSpec(stageFrame: containerBounds, usesVerticalEdgeFeather: false)
        }

        let aspect = max(0.35, min(3.0, effectiveVisualAspectRatio()))

        if aspect < 0.88 {
            // Tall portrait artwork or tall 3:4 HLS motion stream: true full-bleed poster from y = 0 to H
            ambientBackdropImageView.isHidden = true
            blurEffectView.isHidden = true
            return StageLayoutSpec(stageFrame: containerBounds, usesVerticalEdgeFeather: false)
        } else {
            // Square (1:1) or landscape source in Full-Bleed mode:
            // Preserve 100% of horizontal width (drawW = W) so left/right cover art and typography are never cut off,
            // position cleanly below the top status bar / grabber, and extend top & bottom seamlessly via the blurred artwork backdrop.
            let hasBackdropImage = (primaryStaticImageView.image != nil)
            ambientBackdropImageView.isHidden = !hasBackdropImage
            blurEffectView.isHidden = !hasBackdropImage

            let drawW = W
            let naturalDrawH = W / aspect
            let drawH = min(H, max(W * 0.68, naturalDrawH))

            // Keep top of square/landscape hero clear of the Dynamic Island / status bar while staying visually centered
            let minTopClearance = min(max(36, currentSafeTopInset * 0.82), max(0, H - drawH))
            let centeredY = (H - drawH) * 0.44
            let y = min(max(minTopClearance, centeredY), max(0, H - drawH))

            let needsFeather = (drawH < H - 16) && hasBackdropImage
            return StageLayoutSpec(
                stageFrame: CGRect(x: 0, y: y, width: drawW, height: drawH),
                usesVerticalEdgeFeather: needsFeather
            )
        }
    }

    private func computeInnerStaticFrame(imageSize: CGSize?, in stageBounds: CGRect) -> CGRect {
        let W = stageBounds.width
        let H = stageBounds.height
        guard let imgSize = imageSize, imgSize.width > 1, imgSize.height > 1, W > 1, H > 1 else {
            return stageBounds
        }
        let scale = max(W / imgSize.width, H / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let x = (W - drawW) * 0.5
        // For tall portrait images cropped into a shorter container, bias toward upper 28% so faces/heads are never decapitated
        let verticalBias: CGFloat = (imgSize.height > imgSize.width * 1.14) ? 0.28 : 0.50
        let y = (H - drawH) * verticalBias
        return CGRect(x: x, y: y, width: drawW, height: drawH)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            queuePlayer?.pause()
        } else if desiredPlayingState {
            queuePlayer?.play()
        }
    }

    func update(
        staticImage: UIImage?,
        animatedAsset: AnimatedArtworkAsset?,
        isPlaying: Bool,
        isMotionAllowed: Bool,
        presentationMode: UnifiedArtworkPresentationMode,
        safeTopInset: CGFloat = 54,
        trackIdentity: String
    ) {
        let trackChanged = (currentTrackIdentity != trackIdentity)
        currentTrackIdentity = trackIdentity

        let modeChanged = (currentPresentationMode != presentationMode) || (abs(currentSafeTopInset - safeTopInset) > 0.5)
        currentPresentationMode = presentationMode
        currentSafeTopInset = safeTopInset

        // 1. Update static artwork immediately on track change or image resolution
        if primaryStaticImageView.image !== staticImage || trackChanged || modeChanged {
            primaryStaticImageView.image = staticImage
            ambientBackdropImageView.image = staticImage
            setNeedsLayout()
            layoutIfNeeded()
        }

        // 2. If track changed, immediately tear down any previous track's animated layer so it never bleeds over
        if trackChanged {
            teardownAnimatedMedia()
        }

        // 3. Manage animated artwork lifecycle in the exact same coordinate container
        let effectiveAsset: AnimatedArtworkAsset? = isMotionAllowed ? animatedAsset : nil
        desiredPlayingState = isPlaying && isMotionAllowed && (effectiveAsset != nil)

        if effectiveAsset != currentAsset {
            currentAsset = effectiveAsset
            teardownAnimatedMedia(keepCurrentAsset: true)
            if let asset = effectiveAsset {
                startAnimatedAsset(asset, autoPlay: desiredPlayingState)
            }
            setNeedsLayout()
        } else {
            // Same asset: synchronize playback state without resetting the video player
            if desiredPlayingState {
                if window != nil {
                    queuePlayer?.play()
                }
                if case .animatedImage = effectiveAsset {
                    if animatedSequenceImageView.alpha < 1.0 {
                        UIView.animate(withDuration: 0.25) {
                            self.animatedSequenceImageView.alpha = 1.0
                        }
                    }
                } else if videoPlayerView.playerLayer.isReadyForDisplay && videoPlayerView.alpha < 1.0 {
                    UIView.animate(withDuration: 0.25) {
                        self.videoPlayerView.alpha = 1.0
                    }
                }
            } else {
                queuePlayer?.pause()
                if !isMotionAllowed {
                    videoPlayerView.alpha = 0
                    animatedSequenceImageView.alpha = 0
                    setNeedsLayout()
                }
            }
        }
    }

    private func startAnimatedAsset(_ asset: AnimatedArtworkAsset, autoPlay: Bool) {
        switch asset {
        case .video(let url):
            if isRemoteHLSStream(url) {
                configureDirectHLSStream(url: url, autoPlay: autoPlay)
            } else {
                loadLocalVideoOnlyComposition(from: url, autoPlay: autoPlay)
            }
        case .remoteHLS(let url, _):
            configureDirectHLSStream(url: url, autoPlay: autoPlay)
        case .animatedImage(let url):
            loadAnimatedImageSequence(from: url, autoPlay: autoPlay)
        }
    }

    private func isRemoteHLSStream(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return scheme == "https" || scheme == "http" || url.pathExtension.lowercased() == "m3u8"
    }

    private func configureDirectHLSStream(url: URL, autoPlay: Bool) {
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 4.0

        let qPlayer = AVQueuePlayer(playerItem: item)
        qPlayer.isMuted = true
        qPlayer.volume = 0.0
        qPlayer.preventsDisplaySleepDuringVideoPlayback = false
        qPlayer.audiovisualBackgroundPlaybackPolicy = .pauses
        qPlayer.automaticallyWaitsToMinimizeStalling = true

        self.queuePlayer = qPlayer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.videoPlayerView.frame = self.stageContentView.bounds
        self.videoPlayerView.playerLayer.player = qPlayer
        CATransaction.commit()

        presentationSizeObservation = item.observe(\.presentationSize, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard let self else { return }
            let size = observedItem.presentationSize
            guard size.width > 1, size.height > 1 else { return }
            DispatchQueue.main.async {
                if self.activeVideoPresentationSize != size {
                    self.activeVideoPresentationSize = size
                    self.setNeedsLayout()
                    self.layoutIfNeeded()
                }
            }
        }

        readyObservation = videoPlayerView.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard let self else { return }
            if layer.isReadyForDisplay {
                DispatchQueue.main.async {
                    guard self.currentAsset != nil else { return }
                    self.setNeedsLayout()
                    self.layoutIfNeeded()
                    UIView.animate(withDuration: 0.30, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                        self.videoPlayerView.alpha = 1.0
                    }
                }
            }
        }

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            guard let self else { return }
            if observedItem.status == .failed {
                DispatchQueue.main.async {
                    self.videoPlayerView.alpha = 0.0
                    self.queuePlayer?.pause()
                    self.setNeedsLayout()
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self, let player = self.queuePlayer else { return }
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                guard let self, finished, self.desiredPlayingState, self.window != nil else { return }
                self.queuePlayer?.play()
            }
        }

        if autoPlay && window != nil {
            qPlayer.play()
        }
    }

    private func loadLocalVideoOnlyComposition(from url: URL, autoPlay: Bool) {
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let asset = AVURLAsset(url: url)
            do {
                let videoTracks = try await asset.loadTracks(withMediaType: .video)
                guard let firstVideoTrack = videoTracks.first, !Task.isCancelled else { return }
                let duration = try await asset.load(.duration)
                let naturalTransform = (try? await firstVideoTrack.load(.preferredTransform)) ?? .identity
                if let naturalSize = try? await firstVideoTrack.load(.naturalSize) {
                    let transformed = naturalSize.applying(naturalTransform)
                    let resolvedSize = CGSize(width: abs(transformed.width), height: abs(transformed.height))
                    if resolvedSize.width > 1, resolvedSize.height > 1 {
                        self.activeVideoPresentationSize = resolvedSize
                    }
                }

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
                qPlayer.volume = 0.0
                qPlayer.preventsDisplaySleepDuringVideoPlayback = false
                qPlayer.audiovisualBackgroundPlaybackPolicy = .pauses
                let looper = AVPlayerLooper(player: qPlayer, templateItem: templateItem)

                self.queuePlayer = qPlayer
                self.playerLooper = looper
                self.setNeedsLayout()
                self.layoutIfNeeded()
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.videoPlayerView.frame = self.stageContentView.bounds
                self.videoPlayerView.playerLayer.player = qPlayer
                CATransaction.commit()

                self.readyObservation = self.videoPlayerView.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
                    guard let self else { return }
                    if layer.isReadyForDisplay {
                        DispatchQueue.main.async {
                            guard self.currentAsset != nil else { return }
                            self.setNeedsLayout()
                            self.layoutIfNeeded()
                            UIView.animate(withDuration: 0.28, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                                self.videoPlayerView.alpha = 1.0
                            }
                        }
                    }
                }

                if autoPlay && self.window != nil {
                    qPlayer.play()
                }
            } catch {
                AppLogger.artwork.debug("Could not build silent video composition for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func loadAnimatedImageSequence(from url: URL, autoPlay: Bool) {
        loadTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let animated = Self.decodeAnimatedUIImage(from: url), !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.currentAsset == .animatedImage(url) else { return }
                self.animatedSequenceImageView.image = animated
                self.setNeedsLayout()
                self.layoutIfNeeded()
                self.animatedSequenceImageView.frame = self.stageContentView.bounds
                if autoPlay {
                    UIView.animate(withDuration: 0.25) {
                        self.animatedSequenceImageView.alpha = 1.0
                    }
                }
            }
        }
    }

    private nonisolated static func decodeAnimatedUIImage(from url: URL) -> UIImage? {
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

    func teardownAnimatedMedia(keepCurrentAsset: Bool = false) {
        loadTask?.cancel()
        loadTask = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        statusObservation?.invalidate()
        statusObservation = nil
        readyObservation?.invalidate()
        readyObservation = nil
        presentationSizeObservation?.invalidate()
        presentationSizeObservation = nil
        activeVideoPresentationSize = .zero
        playerLooper?.disableLooping()
        playerLooper = nil
        queuePlayer?.pause()
        queuePlayer?.removeAllItems()
        queuePlayer = nil

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoPlayerView.playerLayer.player = nil
        videoPlayerView.alpha = 0
        animatedSequenceImageView.image = nil
        animatedSequenceImageView.alpha = 0
        CATransaction.commit()

        if !keepCurrentAsset {
            currentAsset = nil
        }
    }

    func teardownAll() {
        teardownAnimatedMedia(keepCurrentAsset: false)
        primaryStaticImageView.image = nil
        ambientBackdropImageView.image = nil
    }

    deinit {
        loadTask?.cancel()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        statusObservation?.invalidate()
        readyObservation?.invalidate()
        presentationSizeObservation?.invalidate()
        queuePlayer?.pause()
    }
}

// MARK: - Square / Card Cover Artwork View (Shared by Floating Studio Card, Minimal Framed & Album Detail)

struct MotionArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    var artistName: String? = nil
    var trackTitle: String? = nil
    var hasCustomUserArtwork: Bool = false
    var cornerRadius: CGFloat = 16
    var showShadow: Bool = true
    var ambientShadowColor: Color? = nil
    var isPlaying: Bool = true
    var scalesWhenPaused: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @AppStorage("auric.animatedArtworkSourceMode") private var animatedArtworkSourceModeRaw: String = AnimatedArtworkSourceMode.all.rawValue

    @State private var loadedImage: UIImage?
    @State private var loadedKey: String?
    @State private var discoveredAsset: AnimatedArtworkAsset?

    private var isMotionAllowed: Bool {
        animatedArtworkEnabled
            && animatedArtworkSourceModeRaw != AnimatedArtworkSourceMode.off.rawValue
            && !reduceMotion
    }

    private var displayImage: UIImage? {
        guard let key = artworkKey, !key.isEmpty else { return nil }
        if loadedKey == key, let loadedImage {
            return loadedImage
        }
        return ArtworkCache.shared.cachedImage(forKey: key, fullResolution: true)
            ?? ArtworkCache.shared.cachedImage(forKey: key, fullResolution: false)
    }

    private var trackIdentity: String {
        "\(audioFileURL?.path ?? "")|\(artistName ?? "")|\(albumTitle ?? "")|\(trackTitle ?? "")|\(artworkKey ?? "none")"
    }

    private var resolutionTaskKey: String {
        "\(trackIdentity)|\(hasCustomUserArtwork)|\(animatedArtworkEnabled)|\(animatedArtworkSourceModeRaw)"
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)

            ZStack {
                Color(uiColor: .secondarySystemFill)

                if displayImage != nil || discoveredAsset != nil {
                    UnifiedArtworkSurfaceView(
                        staticImage: displayImage,
                        animatedAsset: discoveredAsset,
                        isPlaying: isPlaying,
                        isMotionAllowed: isMotionAllowed,
                        presentationMode: .squareCover,
                        trackIdentity: trackIdentity
                    )
                    .frame(width: w, height: h)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: max(18, min(52, min(w, h) * 0.32)), weight: .light))
                        .foregroundStyle(.secondary.opacity(0.55))
                }
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.65)
            )
            .shadow(
                color: showShadow ? (ambientShadowColor ?? .black).opacity(isPlaying ? 0.36 : 0.16) : .clear,
                radius: showShadow ? (isPlaying ? 32 : 16) : 0,
                x: 0,
                y: showShadow ? (isPlaying ? 16 : 8) : 0
            )
            .shadow(
                color: showShadow ? Color.black.opacity(isPlaying ? 0.44 : 0.24) : .clear,
                radius: showShadow ? (isPlaying ? 22 : 12) : 0,
                x: 0,
                y: showShadow ? (isPlaying ? 12 : 6) : 0
            )
            .scaleEffect(scalesWhenPaused ? (isPlaying ? 1.0 : 0.86) : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.76), value: isPlaying)
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: artworkKey ?? "none") {
            guard let key = artworkKey, !key.isEmpty else {
                loadedImage = nil
                loadedKey = nil
                return
            }
            if let memHit = ArtworkCache.shared.cachedImage(forKey: key, fullResolution: true) {
                loadedImage = memHit
                loadedKey = key
                return
            }
            let fetched = await ArtworkCache.shared.image(forKey: key, fullResolution: true)
            if !Task.isCancelled {
                loadedImage = fetched
                loadedKey = key
            }
        }
        .task(id: resolutionTaskKey) {
            discoveredAsset = nil
            guard isMotionAllowed else { return }
            let asset = await AnimatedArtworkLocator.resolveAsset(
                audioFileURL: audioFileURL,
                artistName: artistName,
                albumTitle: albumTitle,
                trackTitle: trackTitle,
                albumFolderPath: albumFolderPath,
                preferTall: false,
                hasCustomUserArtwork: hasCustomUserArtwork
            )
            if !Task.isCancelled {
                discoveredAsset = asset
            }
        }
    }
}

// MARK: - Apple Music Full-Bleed Immersive Poster Artwork View (Shared Static + Animated Pipeline)

struct AppleMusicImmersiveHeroArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    var artistName: String? = nil
    var trackTitle: String? = nil
    var hasCustomUserArtwork: Bool = false
    let palette: ArtworkPalette
    let isPlaying: Bool
    let containerWidth: CGFloat
    let heroHeight: CGFloat
    var safeTopInset: CGFloat = 54

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @AppStorage("auric.animatedArtworkSourceMode") private var animatedArtworkSourceModeRaw: String = AnimatedArtworkSourceMode.all.rawValue

    @State private var loadedImage: UIImage?
    @State private var loadedKey: String?
    @State private var discoveredAsset: AnimatedArtworkAsset?

    private var isMotionAllowed: Bool {
        animatedArtworkEnabled
            && animatedArtworkSourceModeRaw != AnimatedArtworkSourceMode.off.rawValue
            && !reduceMotion
    }

    private var displayImage: UIImage? {
        guard let key = artworkKey, !key.isEmpty else { return nil }
        if loadedKey == key, let loadedImage {
            return loadedImage
        }
        return ArtworkCache.shared.cachedImage(forKey: key, fullResolution: true)
            ?? ArtworkCache.shared.cachedImage(forKey: key, fullResolution: false)
    }

    private var trackIdentity: String {
        "\(audioFileURL?.path ?? "")|\(artistName ?? "")|\(albumTitle ?? "")|\(trackTitle ?? "")|\(artworkKey ?? "none")"
    }

    private var resolutionTaskKey: String {
        "\(trackIdentity)|\(hasCustomUserArtwork)|\(animatedArtworkEnabled)|\(animatedArtworkSourceModeRaw)"
    }

    /// Apple Music full-bleed optical dissolve mask:
    /// Crisp full-bleed artwork from physical y = 0 (behind Dynamic Island) across the upper 80% of the poster stage,
    /// followed by a smooth multi-stop optical fade into the blurred artwork halo and ambient palette backdrop behind the Track Title.
    private var fullBleedPosterMask: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0.0),
                .init(color: .black, location: 0.78),
                .init(color: .black.opacity(0.68), location: 0.87),
                .init(color: .black.opacity(0.28), location: 0.94),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        let safeW = max(100, containerWidth)
        let safeH = max(200, heroHeight)

        ZStack(alignment: .top) {
            if displayImage != nil || discoveredAsset != nil {
                // 1. Soft progressive bottom halo derived from the static artwork so the lower edge melts into the backdrop
                if let image = displayImage {
                    Color.clear
                        .frame(width: safeW, height: safeH)
                        .overlay {
                            Image(uiImage: image)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                        }
                        .clipped()
                        .blur(radius: 32)
                        .scaleEffect(1.10)
                        .frame(width: safeW, height: safeH)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .clear, location: 0.62),
                                    .init(color: .black.opacity(0.85), location: 0.82),
                                    .init(color: .black.opacity(0.45), location: 0.93),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }

                // 2. Unified UIKit-backed static + animated poster surface (100% identical bounds & aspect-fill pipeline)
                UnifiedArtworkSurfaceView(
                    staticImage: displayImage,
                    animatedAsset: discoveredAsset,
                    isPlaying: isPlaying,
                    isMotionAllowed: isMotionAllowed,
                    presentationMode: .fullBleedPoster,
                    safeTopInset: safeTopInset,
                    trackIdentity: trackIdentity
                )
                .frame(width: safeW, height: safeH)
                .mask(fullBleedPosterMask)
            } else {
                // Atmospheric fallback when track has no embedded or folder cover art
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
                        .font(.system(size: 82, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.28))
                        .offset(y: -14)
                }
                .frame(width: safeW, height: safeH)
            }

            // 3. Subtle top status-bar legibility scrim so clock, Dynamic Island, battery, and grabber remain crisp over bright covers
            LinearGradient(
                colors: [
                    Color.black.opacity(0.22),
                    Color.black.opacity(0.06),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: safeW, height: 88)
            .allowsHitTesting(false)
        }
        .frame(width: safeW, height: safeH, alignment: .top)
        .clipped()
        .task(id: artworkKey ?? "none") {
            guard let key = artworkKey, !key.isEmpty else {
                loadedImage = nil
                loadedKey = nil
                return
            }
            if let memHit = ArtworkCache.shared.cachedImage(forKey: key, fullResolution: true) {
                loadedImage = memHit
                loadedKey = key
                return
            }
            let fetched = await ArtworkCache.shared.image(forKey: key, fullResolution: true)
            if !Task.isCancelled {
                loadedImage = fetched
                loadedKey = key
            }
        }
        .task(id: resolutionTaskKey) {
            discoveredAsset = nil
            guard isMotionAllowed else { return }
            let asset = await AnimatedArtworkLocator.resolveAsset(
                audioFileURL: audioFileURL,
                artistName: artistName,
                albumTitle: albumTitle,
                trackTitle: trackTitle,
                albumFolderPath: albumFolderPath,
                preferTall: true,
                hasCustomUserArtwork: hasCustomUserArtwork
            )
            if !Task.isCancelled {
                discoveredAsset = asset
            }
        }
    }
}
