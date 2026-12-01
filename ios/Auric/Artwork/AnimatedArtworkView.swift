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

    /// Resolves animated artwork in layered order respecting user customization:
    /// 1. Local sidecar looping video or animated image in the track/album folder
    /// 2. Cached or live Apple Music HLS animated artwork stream (`m8tec` API) when source mode is `.all`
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

// MARK: - Apple Music Style Cover Artwork (Static + Automatic Sidecar & HLS Motion)

struct MotionArtworkView: View {
    let artworkKey: String?
    let audioFileURL: URL?
    let albumTitle: String?
    let albumFolderPath: String?
    var artistName: String? = nil
    var trackTitle: String? = nil
    var hasCustomUserArtwork: Bool = false
    var cornerRadius: CGFloat = 14
    var showShadow: Bool = true
    var ambientShadowColor: Color? = nil
    var isPlaying: Bool = true
    var scalesWhenPaused: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @AppStorage("auric.animatedArtworkSourceMode") private var animatedArtworkSourceModeRaw: String = AnimatedArtworkSourceMode.all.rawValue
    @State private var discoveredAsset: AnimatedArtworkAsset?

    private var isMotionAllowed: Bool {
        animatedArtworkEnabled
            && animatedArtworkSourceModeRaw != AnimatedArtworkSourceMode.off.rawValue
            && !reduceMotion
    }

    private var resolutionTaskKey: String {
        "\(audioFileURL?.path ?? "")|\(artistName ?? "")|\(albumTitle ?? "")|\(artworkKey ?? "")|\(hasCustomUserArtwork)|\(animatedArtworkEnabled)|\(animatedArtworkSourceModeRaw)"
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)

            ZStack {
                ArtworkImageView(
                    artworkKey: artworkKey,
                    cornerRadius: cornerRadius,
                    fullResolution: true,
                    showShadow: false,
                    showBorder: false
                )
                .frame(width: w, height: h)

                if let asset = discoveredAsset, isPlaying && isMotionAllowed {
                    Group {
                        switch asset {
                        case .video(let url), .remoteHLS(let url, _):
                            SilentLoopingVideoPlayerView(videoURL: url, isPlaying: isPlaying)
                        case .animatedImage(let url):
                            AnimatedCGImageSequenceView(imageURL: url)
                        }
                    }
                    .frame(width: w, height: h)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .transition(.opacity)
                }
            }
            .frame(width: w, height: h)
            .clipped()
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
            .scaleEffect(scalesWhenPaused ? (isPlaying ? 1.0 : 0.85) : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.76), value: isPlaying)
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: resolutionTaskKey) {
            discoveredAsset = nil
            guard isMotionAllowed else {
                return
            }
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
                withAnimation(.easeInOut(duration: 0.35)) {
                    discoveredAsset = asset
                }
            }
        }
    }
}

// MARK: - Apple Music Expansive Full-Bleed Progressive-Blur Hero Artwork View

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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.animatedArtworkEnabled") private var animatedArtworkEnabled: Bool = true
    @AppStorage("auric.animatedArtworkSourceMode") private var animatedArtworkSourceModeRaw: String = AnimatedArtworkSourceMode.all.rawValue
    @AppStorage("auric.heroArtworkScalingMode") private var heroScalingModeRaw: String = HeroArtworkScalingMode.smartAspect.rawValue

    @State private var loadedImage: UIImage?
    @State private var loadedKey: String?
    @State private var discoveredAsset: AnimatedArtworkAsset?

    private var isMotionAllowed: Bool {
        animatedArtworkEnabled
            && animatedArtworkSourceModeRaw != AnimatedArtworkSourceMode.off.rawValue
            && !reduceMotion
    }

    private var heroScalingMode: HeroArtworkScalingMode {
        HeroArtworkScalingMode(rawValue: heroScalingModeRaw) ?? .smartAspect
    }

    private var displayImage: UIImage? {
        guard let key = artworkKey, !key.isEmpty else { return nil }
        if loadedKey == key, let loadedImage {
            return loadedImage
        }
        return ArtworkCache.shared.cachedImage(forKey: key, fullResolution: true)
            ?? ArtworkCache.shared.cachedImage(forKey: key, fullResolution: false)
    }

    private var isStaticImagePortrait: Bool {
        guard let img = displayImage else { return false }
        let w = max(1, img.size.width)
        let h = max(1, img.size.height)
        return (h / w) >= 1.08
    }

    private var resolutionTaskKey: String {
        "\(audioFileURL?.path ?? "")|\(artistName ?? "")|\(albumTitle ?? "")|\(artworkKey ?? "")|\(hasCustomUserArtwork)|\(animatedArtworkEnabled)|\(animatedArtworkSourceModeRaw)"
    }

    /// Authentic Apple Music bottom optical dissolve mask matching IMG_6205.png:
    /// Crisp artwork across the upper 86% of the hero stage, followed by a smooth 14% dissolve into the palette backdrop
    /// immediately above the track title row.
    private var unifiedHeroMask: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0.0),
                .init(color: .black, location: 0.85),
                .init(color: .black.opacity(0.62), location: 0.93),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Top soft blend mask when a 1:1 square cover is anchored above the track title inside the taller hero stage,
    /// seamlessly blending its top edge into the blurred top-crown extension behind the Dynamic Island.
    private var squareSmartAspectMask: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .black.opacity(0.68), location: 0.07),
                .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.85),
                .init(color: .black.opacity(0.62), location: 0.93),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        let safeW = max(100, containerWidth)
        let safeH = max(180, heroHeight)
        let useFullPortraitStageForStatic = (heroScalingMode == .fullBleedFill) || isStaticImagePortrait || (safeH <= safeW * 1.04)
        let squareCoverHeight = min(safeH, max(safeW, safeH * 0.84))

        ZStack(alignment: .bottom) {
            if let image = displayImage {
                // 1. Continuous blurred ambient artwork fill across the entire hero stage (`safeW × safeH`)
                // Guarantees zero empty gap behind the Dynamic Island and a soft optical halo at the bottom transition
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: safeW, height: safeH)
                    .clipped()
                    .blur(radius: 28)
                    .scaleEffect(1.12)
                    .frame(width: safeW, height: safeH)
                    .clipped()
                    .mask(unifiedHeroMask)

                // 2. Crisp primary static artwork:
                // - Portrait (3:4) or Full-Bleed mode: fills `safeW × safeH` edge-to-edge.
                // - Square (1:1) in Smart Aspect mode: preserves full horizontal cover composition (`safeW × squareCoverHeight`)
                //   anchored at the bottom above the Track Title while its top edge blends smoothly into the blurred crown.
                if useFullPortraitStageForStatic {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: safeW, height: safeH, alignment: .center)
                        .clipped()
                        .mask(unifiedHeroMask)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: safeW, height: squareCoverHeight, alignment: .center)
                        .clipped()
                        .mask(squareSmartAspectMask)
                        .frame(width: safeW, height: safeH, alignment: .bottom)
                }
            } else {
                // Atmospheric fallback when track has no embedded/folder cover art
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
                        .offset(y: -10)
                }
                .frame(width: safeW, height: safeH)
            }

            // 3. Synchronized sidecar motion video or Apple Music HLS animated artwork:
            // Uses tall full-stage framing (`safeW × safeH`) when the stream is `url_tall` (3:4) or in `.fullBleedFill` mode,
            // and smart square framing (`safeW × squareCoverHeight`) when the stream is 1:1 square in `.smartAspect` mode.
            if let asset = discoveredAsset, isPlaying && isMotionAllowed {
                let useFullPortraitStageForMotion = (heroScalingMode == .fullBleedFill)
                    || asset.isTallStream
                    || isStaticImagePortrait
                    || (safeH <= safeW * 1.04)
                let motionHeight = useFullPortraitStageForMotion ? safeH : squareCoverHeight

                Group {
                    switch asset {
                    case .video(let url), .remoteHLS(let url, _):
                        SilentLoopingVideoPlayerView(videoURL: url, isPlaying: isPlaying)
                    case .animatedImage(let url):
                        AnimatedCGImageSequenceView(imageURL: url)
                    }
                }
                .frame(width: safeW, height: motionHeight)
                .clipped()
                .mask(useFullPortraitStageForMotion ? unifiedHeroMask : squareSmartAspectMask)
                .frame(width: safeW, height: safeH, alignment: .bottom)
                .transition(.opacity)
            }

            // 4. Subtle top status-bar legibility gradient so clock, Dynamic Island, battery, and grabber are always crisp
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.22),
                        Color.black.opacity(0.06),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: safeW, height: 86)

                Spacer(minLength: 0)
            }
            .frame(width: safeW, height: safeH)
            .allowsHitTesting(false)
        }
        .frame(width: safeW, height: safeH)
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
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                    loadedImage = fetched
                    loadedKey = key
                }
            }
        }
        .task(id: resolutionTaskKey) {
            discoveredAsset = nil
            guard isMotionAllowed else {
                return
            }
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
                withAnimation(.easeInOut(duration: 0.35)) {
                    discoveredAsset = asset
                }
            }
        }
    }
}

// MARK: - Native Silent Looping Video & HLS (.m3u8) Player View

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

    static func dismantleUIView(_ uiView: LoopingPlayerContainerView, coordinator: ()) {
        uiView.teardownPlayer()
    }
}

final class LoopingPlayerContainerView: UIView {
    private let playerLayer = AVPlayerLayer()
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var readyObservation: NSKeyValueObservation?
    private var currentURL: URL?
    private var desiredPlayingState: Bool = false
    private var loadTask: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        layer.masksToBounds = true
        alpha = 0
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.masksToBounds = true
        layer.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Disable implicit CoreAnimation 0.25s position/bounds animations so the video layer never flies across the screen
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            queuePlayer?.pause()
        } else if desiredPlayingState {
            queuePlayer?.play()
        }
    }

    func configure(with url: URL, shouldPlay: Bool) {
        updatePlayback(with: url, shouldPlay: shouldPlay)
    }

    func updatePlayback(with url: URL, shouldPlay: Bool) {
        desiredPlayingState = shouldPlay
        if currentURL != url {
            currentURL = url
            startPlaybackPipeline(for: url, autoPlay: shouldPlay)
        } else {
            if shouldPlay && window != nil {
                queuePlayer?.play()
            } else {
                queuePlayer?.pause()
            }
        }
    }

    private func isRemoteHLSStream(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return scheme == "https" || scheme == "http" || url.pathExtension.lowercased() == "m3u8"
    }

    private func startPlaybackPipeline(for url: URL, autoPlay: Bool) {
        teardownPlayer(keepCurrentURL: true)

        if isRemoteHLSStream(url) {
            configureDirectHLSStream(url: url, autoPlay: autoPlay)
        } else {
            loadLocalVideoOnlyComposition(from: url, autoPlay: autoPlay)
        }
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
        self.playerLayer.frame = self.bounds
        self.playerLayer.player = qPlayer
        CATransaction.commit()

        // Observe when first video frame is ready so we crossfade over static artwork cleanly
        readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard let self else { return }
            if layer.isReadyForDisplay {
                DispatchQueue.main.async {
                    UIView.animate(withDuration: 0.32) {
                        self.alpha = 1.0
                    }
                }
            }
        }

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            guard let self else { return }
            if observedItem.status == .failed {
                DispatchQueue.main.async {
                    self.alpha = 0.0
                    self.queuePlayer?.pause()
                }
            }
        }

        // Seamless infinite loop for HLS .m3u8 streams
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

        if autoPlay {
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
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.playerLayer.frame = self.bounds
                self.playerLayer.player = qPlayer
                CATransaction.commit()

                self.readyObservation = self.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
                    guard let self else { return }
                    if layer.isReadyForDisplay {
                        DispatchQueue.main.async {
                            UIView.animate(withDuration: 0.28) {
                                self.alpha = 1.0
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

    func teardownPlayer(keepCurrentURL: Bool = false) {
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
        playerLooper?.disableLooping()
        playerLooper = nil
        queuePlayer?.pause()
        queuePlayer?.removeAllItems()
        queuePlayer = nil
        playerLayer.player = nil
        alpha = 0
        if !keepCurrentURL {
            currentURL = nil
        }
    }

    deinit {
        loadTask?.cancel()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        statusObservation?.invalidate()
        readyObservation?.invalidate()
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
