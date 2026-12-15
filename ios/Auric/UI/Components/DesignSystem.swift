import AVFoundation
import AVKit
import MediaPlayer
import Observation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Auric Design Tokens

enum AuricTheme {
    static let accent = Color("AccentColor")
    static let appleMusicRed = Color(red: 0.980, green: 0.141, blue: 0.235) // #FA243C
    static let defaultPinkRed = appleMusicRed
    static let hiResGold = Color(red: 0.96, green: 0.79, blue: 0.34)
    static let bitPerfectGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
}

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "System"
    case dark = "Dark"
    case light = "Light"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

// MARK: - Zero-Delay Responsive Spring Button Style

struct ScaleTouchButtonStyle: ButtonStyle {
    var scaleAmount: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.15, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

// MARK: - Native iOS 26/27 Liquid Glass Primitives (with Specular iOS 17–25 Fallback)

struct AuricGlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct AuricTranslucentCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            fallbackMaterial(content)
        }
        #else
        fallbackMaterial(content)
        #endif
    }

    private func fallbackMaterial(_ content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.6
                    )
            )
    }
}

struct AuricGlassCapsuleModifier: ViewModifier {
    var clear: Bool = false
    var interactive: Bool = false
    var tint: Color? = nil

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(resolvedGlass, in: Capsule())
        } else {
            fallbackCapsule(content)
        }
        #else
        fallbackCapsule(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var resolvedGlass: Glass {
        var style: Glass = clear ? .clear : .regular
        if let tint {
            style = style.tint(tint)
        }
        if interactive {
            style = style.interactive()
        }
        return style
    }
    #endif

    private func fallbackCapsule(_ content: Content) -> some View {
        content
            .background(
                Capsule()
                    .fill(tint != nil ? AnyShapeStyle(tint!) : AnyShapeStyle(.ultraThinMaterial))
                    .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 6)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            )
    }
}

struct AuricGlassCircleModifier: ViewModifier {
    var clear: Bool = false
    var interactive: Bool = true
    var tint: Color? = nil

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(resolvedGlass, in: Circle())
        } else {
            fallbackCircle(content)
        }
        #else
        fallbackCircle(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var resolvedGlass: Glass {
        var style: Glass = clear ? .clear : .regular
        if let tint {
            style = style.tint(tint)
        }
        if interactive {
            style = style.interactive()
        }
        return style
    }
    #endif

    private func fallbackCircle(_ content: Content) -> some View {
        content
            .background(
                Circle()
                    .fill(tint != nil ? AnyShapeStyle(tint!) : AnyShapeStyle(.ultraThinMaterial))
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.35), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.6
                    )
            )
    }
}

struct AuricPrimaryGlassButtonModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(AuricTheme.appleMusicRed)
        } else {
            content
                .buttonStyle(ScaleTouchButtonStyle())
                .background(Capsule().fill(AuricTheme.appleMusicRed))
        }
        #else
        content
            .buttonStyle(ScaleTouchButtonStyle())
            .background(Capsule().fill(AuricTheme.appleMusicRed))
        #endif
    }
}

struct AuricSecondaryGlassButtonModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        } else {
            content
                .buttonStyle(ScaleTouchButtonStyle())
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                        )
                )
        }
        #else
        content
            .buttonStyle(ScaleTouchButtonStyle())
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
            )
        #endif
    }
}

struct AuricTabBottomClearanceModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // Native iOS 26/27 TabView + tabViewBottomAccessory automatically insets scrollable content.
            content.padding(.bottom, 24)
        } else {
            content.padding(.bottom, 108)
        }
        #else
        content.padding(.bottom, 108)
        #endif
    }
}

struct AuricSheetGlassPresentationModifier: ViewModifier {
    var cornerRadius: CGFloat = 34

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .presentationCornerRadius(cornerRadius)
            .presentationDragIndicator(.visible)
    }
}

extension View {
    func auricGlassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(AuricTranslucentCardModifier(cornerRadius: cornerRadius))
    }

    func auricGlassCapsule(clear: Bool = false, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(AuricGlassCapsuleModifier(clear: clear, interactive: interactive, tint: tint))
    }

    func auricGlassCircle(clear: Bool = false, interactive: Bool = true, tint: Color? = nil) -> some View {
        modifier(AuricGlassCircleModifier(clear: clear, interactive: interactive, tint: tint))
    }

    func auricPrimaryGlassButton() -> some View {
        modifier(AuricPrimaryGlassButtonModifier())
    }

    func auricSecondaryGlassButton() -> some View {
        modifier(AuricSecondaryGlassButtonModifier())
    }

    func auricTabBottomClearance() -> some View {
        modifier(AuricTabBottomClearanceModifier())
    }

    func auricSheetPresentation(cornerRadius: CGFloat = 34) -> some View {
        modifier(AuricSheetGlassPresentationModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Reusable Apple Music Section Header

struct AuricSectionHeader<Destination: View>: View {
    let title: String
    let destination: (() -> Destination)?

    init(_ title: String, @ViewBuilder destination: @escaping () -> Destination) {
        self.title = title
        self.destination = destination
    }

    var body: some View {
        if let destination {
            NavigationLink(destination: destination) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.secondary.opacity(0.72))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.3)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension AuricSectionHeader where Destination == EmptyView {
    init(_ title: String) {
        self.title = title
        self.destination = nil
    }
}

// MARK: - Reusable Apple Music Liquid Glass Play & Shuffle Action Bar

struct AuricPlayShuffleBar: View {
    let onPlay: () -> Void
    let onShuffle: () -> Void

    var body: some View {
        AuricGlassGroup(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    Haptics.mediumImpact()
                    onPlay()
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, verticalLabelPadding)
                }
                .auricPrimaryGlassButton()

                Button {
                    Haptics.mediumImpact()
                    onShuffle()
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, verticalLabelPadding)
                }
                .auricSecondaryGlassButton()
            }
        }
    }

    private var verticalLabelPadding: CGFloat {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return 2
        }
        #endif
        return 12
    }
}

// MARK: - Apple Music iOS 26 Centered 3-Button Action Cluster (Shuffle • Play • Contextual)

struct AuricAppleMusicActionCluster: View {
    let onPlay: () -> Void
    let onShuffle: () -> Void
    var trailingIcon: String? = nil
    var trailingAccessibilityLabel: String = "More"
    var onTrailingTap: (() -> Void)? = nil
    var isOnDarkTintedSurface: Bool = true
    var accentTextColor: Color = Color(red: 0.12, green: 0.12, blue: 0.14)

    var body: some View {
        HStack(spacing: 14) {
            Button {
                Haptics.mediumImpact()
                onShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isOnDarkTintedSurface ? Color.white : AuricTheme.appleMusicRed)
                    .frame(width: 46, height: 46)
                    .background(
                        Circle()
                            .fill(isOnDarkTintedSurface ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                    )
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
            .accessibilityLabel("Shuffle")

            Button {
                Haptics.mediumImpact()
                onPlay()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text("Play")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(isOnDarkTintedSurface ? accentTextColor : Color.white)
                .frame(minWidth: 164, maxWidth: 204)
                .frame(height: 46)
                .background(
                    Capsule()
                        .fill(isOnDarkTintedSurface ? Color.white.opacity(0.95) : AuricTheme.appleMusicRed)
                )
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
            .accessibilityLabel("Play")

            if let trailingIcon, let onTrailingTap {
                Button {
                    Haptics.selection()
                    onTrailingTap()
                } label: {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isOnDarkTintedSurface ? Color.white : AuricTheme.appleMusicRed)
                        .frame(width: 46, height: 46)
                        .background(
                            Circle()
                                .fill(isOnDarkTintedSurface ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                        )
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                .accessibilityLabel(trailingAccessibilityLabel)
            }
        }
    }
}

// MARK: - Artwork Image View (Strict Bounds-Safe Fill, Zero Stale Key Flash)

struct ArtworkImageView: View {
    let artworkKey: String?
    var cornerRadius: CGFloat = 10
    var fullResolution: Bool = false
    var showShadow: Bool = false
    var contentMode: ContentMode = .fill
    var showPlaceholderIcon: Bool = true
    var showBorder: Bool = true

    @State private var loadedImage: UIImage?
    @State private var loadedKey: String?

    private var activeImage: UIImage? {
        guard let key = artworkKey, !key.isEmpty else { return nil }
        if loadedKey == key, let loadedImage {
            return loadedImage
        }
        if let exactHit = ArtworkCache.shared.cachedImage(forKey: key, fullResolution: fullResolution) {
            return exactHit
        }
        if fullResolution, let thumbFallback = ArtworkCache.shared.cachedImage(forKey: key, fullResolution: false) {
            return thumbFallback
        }
        return nil
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)

            ZStack {
                if showPlaceholderIcon {
                    Color(uiColor: .secondarySystemFill)
                }

                if let image = activeImage {
                    let imgW = max(1, image.size.width)
                    let imgH = max(1, image.size.height)
                    let scale = (contentMode == .fill)
                        ? max(w / imgW, h / imgH)
                        : min(w / imgW, h / imgH)
                    let drawW = imgW * scale
                    let drawH = imgH * scale
                    let isTallPortrait = (contentMode == .fill) && (imgH > imgW * 1.14) && (drawH > h + 1)
                    let yOffset = isTallPortrait ? ((drawH - h) * 0.18) : 0

                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: drawW, height: drawH)
                        .offset(x: 0, y: yOffset)
                        .frame(width: w, height: h, alignment: .center)
                        .clipped()
                } else if showPlaceholderIcon {
                    Image(systemName: "music.note")
                        .font(.system(size: max(12, min(38, min(w, h) * 0.34)), weight: .medium))
                        .foregroundStyle(.secondary.opacity(0.55))
                }
            }
            .frame(width: w, height: h, alignment: .center)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(showBorder ? 0.08 : 0.0), lineWidth: showBorder ? 0.5 : 0.0)
        )
        .shadow(
            color: showShadow ? Color.black.opacity(0.32) : .clear,
            radius: showShadow ? 24 : 0,
            x: 0,
            y: showShadow ? 14 : 0
        )
        .task(id: "\(artworkKey ?? "none")_\(fullResolution)") {
            guard let key = artworkKey, !key.isEmpty else {
                loadedImage = nil
                loadedKey = nil
                return
            }
            if let memoryHit = ArtworkCache.shared.cachedImage(forKey: key, fullResolution: fullResolution) {
                loadedImage = memoryHit
                loadedKey = key
                return
            }
            let fetched = await ArtworkCache.shared.image(forKey: key, fullResolution: fullResolution)
            if !Task.isCancelled {
                loadedImage = fetched
                loadedKey = key
            }
        }
    }
}

// MARK: - 2x2 Mosaic Cover View for Playlists

struct PlaylistMosaicCoverView: View {
    let artworkKeys: [String]
    var cornerRadius: CGFloat = 12
    var isSmartPlaylist: Bool = false

    private var cleanKeys: [String] {
        artworkKeys.filter { !$0.isEmpty }
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let halfW = w / 2
            let halfH = h / 2
            let keys = cleanKeys

            ZStack {
                if keys.count >= 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ArtworkImageView(artworkKey: keys[0], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                            ArtworkImageView(artworkKey: keys[1], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                        }
                        HStack(spacing: 0) {
                            ArtworkImageView(artworkKey: keys[2], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                            ArtworkImageView(artworkKey: keys[3], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                        }
                    }
                    .frame(width: w, height: h)
                } else if keys.count == 3 {
                    HStack(spacing: 0) {
                        ArtworkImageView(artworkKey: keys[0], cornerRadius: 0, showBorder: false)
                            .frame(width: halfW, height: h)
                        VStack(spacing: 0) {
                            ArtworkImageView(artworkKey: keys[1], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                            ArtworkImageView(artworkKey: keys[2], cornerRadius: 0, showBorder: false)
                                .frame(width: halfW, height: halfH)
                        }
                    }
                    .frame(width: w, height: h)
                } else if keys.count == 2 {
                    HStack(spacing: 0) {
                        ArtworkImageView(artworkKey: keys[0], cornerRadius: 0, showBorder: false)
                            .frame(width: halfW, height: h)
                        ArtworkImageView(artworkKey: keys[1], cornerRadius: 0, showBorder: false)
                            .frame(width: halfW, height: h)
                    }
                    .frame(width: w, height: h)
                } else if let first = keys.first {
                    ArtworkImageView(artworkKey: first, cornerRadius: 0, showBorder: false)
                        .frame(width: w, height: h)
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [
                                AuricTheme.appleMusicRed.opacity(0.92),
                                Color(red: 0.44, green: 0.08, blue: 0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: isSmartPlaylist ? "sparkles" : "music.note.list")
                            .font(.system(size: max(18, min(w, h) * 0.34), weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(width: w, height: h)
                }
            }
            .frame(width: w, height: h)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
        }
    }
}

// MARK: - Subtle Apple Music Lossless Liquid Glass Pill

struct QualityBadgeButton: View {
    let label: String
    let isHiRes: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.lightImpact()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "waveform")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isHiRes ? AuricTheme.hiResGold : .white.opacity(0.76))

                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.84))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.14))
            )
        }
        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
        .accessibilityLabel("\(label). Tap for audio quality details.")
    }
}

// MARK: - Apple Music Animated Playing Equalizer Bars

struct AnimatedEqualizerBars: View {
    var isPlaying: Bool
    var color: Color = AuricTheme.appleMusicRed
    var barWidth: CGFloat = 2.6
    var maxHeight: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var shouldAnimate: Bool {
        isPlaying && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !shouldAnimate)) { timeline in
            let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0 ..< 3, id: \.self) { index in
                    let phase = Double(index) * 1.45
                    let speed = 5.4 + Double(index) * 1.15
                    let normalized = shouldAnimate
                        ? (0.28 + 0.72 * abs(sin(t * speed + phase)))
                        : (isPlaying ? [0.55, 0.92, 0.42][index] : 0.24)
                    Capsule()
                        .fill(color)
                        .frame(width: barWidth, height: max(3, maxHeight * normalized))
                }
            }
            .frame(height: maxHeight, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Apple Music Editorial Mix Poster Card ("Playlists Made for You")

struct EditorialMixPosterCard: View {
    let title: String
    let subtitle: String
    let gradientColors: [Color]
    var artworkKey: String? = nil

    var body: some View {
        ZStack {
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if let artworkKey, !artworkKey.isEmpty {
                ArtworkImageView(
                    artworkKey: artworkKey,
                    cornerRadius: 0,
                    showPlaceholderIcon: false,
                    showBorder: false
                )
                .blur(radius: 44)
                .scaleEffect(1.32)
                .opacity(0.24)
                .blendMode(.softLight)
            }

            // Atmospheric bloom in upper-right matching Apple Music Top Picks / Playlists Made for You posters
            RadialGradient(
                colors: [Color.white.opacity(0.26), Color.clear],
                center: .init(x: 0.68, y: 0.28),
                startRadius: 12,
                endRadius: 210
            )

            // Bottom subtle legibility vignette for artist list
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0.0),
                    .init(color: Color.clear, location: 0.56),
                    .init(color: Color.black.opacity(0.36), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Spacer()
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .bold))
                    Text("Auric")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.92))

                Spacer(minLength: 20)

                Text(title)
                    .font(.system(size: 38, weight: .bold))
                    .tracking(-0.9)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
                    .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: .infinity, alignment: .center)

                Spacer(minLength: 24)

                Text(subtitle)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.90))
                    .lineLimit(3)
                    .lineSpacing(2.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
        }
        .frame(width: 262, height: 348)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.26), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.65
                )
        )
        .shadow(color: (gradientColors.first ?? .black).opacity(0.24), radius: 14, x: 0, y: 8)
    }
}

// MARK: - Apple Music Editorial Station Tile ("Quick Play")

struct EditorialStationCard: View {
    let title: String
    let subtitle: String
    let colors: [Color]
    var symbolName: String = "dot.radiowaves.left.and.right"
    var artworkKey: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Bold layered geometric prisms reminiscent of iOS 26 Apple Music graphic covers
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.32), Color.white.opacity(0.02)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: w * 0.92, height: h * 0.92)
                            .rotationEffect(.degrees(38))
                            .offset(x: -w * 0.24, y: 0)

                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.24), Color.black.opacity(0.10)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: w * 0.72, height: h * 0.72)
                            .rotationEffect(.degrees(38))
                            .offset(x: -w * 0.42, y: 0)
                    }
                    .frame(width: w, height: h)
                }

                if let artworkKey, !artworkKey.isEmpty {
                    ArtworkImageView(
                        artworkKey: artworkKey,
                        cornerRadius: 0,
                        showPlaceholderIcon: false,
                        showBorder: false
                    )
                    .opacity(0.20)
                    .blendMode(.overlay)
                }

                VStack {
                    HStack(spacing: 3) {
                        Spacer()
                        Image(systemName: "waveform")
                            .font(.system(size: 10, weight: .bold))
                        Text("Auric")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(.white.opacity(0.90))
                    Spacer()
                    HStack {
                        Image(systemName: symbolName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                    }
                }
                .padding(12)
            }
            .frame(width: 168, height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: 168, alignment: .leading)
    }
}

// MARK: - Apple Music Knobless Expanding Hardware Volume Bar

@Observable
final class SystemVolumeObserver {
    var volume: Float = AVAudioSession.sharedInstance().outputVolume
    private var observation: NSKeyValueObservation?

    init() {
        let session = AVAudioSession.sharedInstance()
        self.volume = session.outputVolume
        self.observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let newValue = change.newValue else { return }
            DispatchQueue.main.async {
                self?.volume = newValue
            }
        }
    }

    deinit {
        observation?.invalidate()
    }
}

private struct HiddenHardwareVolumeBridge: UIViewRepresentable {
    @Binding var targetVolume: Float?

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
        view.alpha = 0.001
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {
        guard let target = targetVolume else { return }
        if let slider = uiView.subviews.first(where: { $0 is UISlider }) as? UISlider {
            if abs(slider.value - target) > 0.005 {
                slider.setValue(target, animated: false)
                slider.sendActions(for: .valueChanged)
            }
        }
        DispatchQueue.main.async {
            if self.targetVolume == target {
                self.targetVolume = nil
            }
        }
    }
}

// MARK: - Authentic Apple Music Transport Button Style (Zero-Lag Circular Press Halo + Spring Bounce)

struct AppleMusicTransportButtonStyle: ButtonStyle {
    var haloDiameter: CGFloat = 62
    var scaleAmount: CGFloat = 0.84

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(configuration.isPressed ? 0.18 : 0.0))
                .frame(width: haloDiameter, height: haloDiameter)
                .scaleEffect(configuration.isPressed ? 1.0 : 0.75)

            configuration.label
                .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
                .opacity(configuration.isPressed ? 0.94 : 1.0)
        }
        .contentShape(Rectangle())
        .animation(.spring(response: 0.14, dampingFraction: 0.74), value: configuration.isPressed)
    }
}

// MARK: - Apple Music Auto-Scrolling Overflow Marquee Text

struct AppleMusicMarqueeText: View {
    let text: String
    var font: Font = .system(size: 21, weight: .bold)
    var foregroundStyle: Color = .white
    var spacing: CGFloat = 44

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.marqueeScrollingTitlesEnabled") private var marqueeEnabled: Bool = true
    @State private var containerWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var animationTask: Task<Void, Never>?

    private var shouldScroll: Bool {
        marqueeEnabled && !reduceMotion && textWidth > containerWidth + 2 && containerWidth > 20
    }

    var body: some View {
        GeometryReader { geo in
            let availWidth = geo.size.width
            ZStack(alignment: .leading) {
                // Hidden sizer to measure exact intrinsic single-line text width
                Text(text)
                    .font(font)
                    .fixedSize(horizontal: true, vertical: false)
                    .hidden()
                    .background(
                        GeometryReader { textGeo in
                            Color.clear
                                .onAppear {
                                    containerWidth = availWidth
                                    textWidth = textGeo.size.width
                                }
                                .onChange(of: textGeo.size.width) { _, newW in
                                    textWidth = newW
                                }
                                .onChange(of: availWidth) { _, newAvail in
                                    containerWidth = newAvail
                                }
                        }
                    )

                if shouldScroll {
                    HStack(spacing: spacing) {
                        Text(text)
                            .font(font)
                            .foregroundStyle(foregroundStyle)
                            .fixedSize(horizontal: true, vertical: false)

                        Text(text)
                            .font(font)
                            .foregroundStyle(foregroundStyle)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .offset(x: offset)
                    .frame(width: availWidth, alignment: .leading)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: offset < -2 ? .clear : .black, location: 0.0),
                                .init(color: .black, location: offset < -2 ? 0.05 : 0.0),
                                .init(color: .black, location: 0.92),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                } else {
                    Text(text)
                        .font(font)
                        .foregroundStyle(foregroundStyle)
                        .lineLimit(1)
                        .frame(width: availWidth, alignment: .leading)
                }
            }
        }
        .frame(height: 26)
        .task(id: "\(text)_\(shouldScroll)") {
            animationTask?.cancel()
            offset = 0
            guard shouldScroll else { return }
            animationTask = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 2_400_000_000)
                    guard !Task.isCancelled, shouldScroll else { break }
                    let distance = textWidth + spacing
                    let duration = max(4.5, Double(distance) / 34.0)
                    withAnimation(.linear(duration: duration)) {
                        offset = -distance
                    }
                    try? await Task.sleep(nanoseconds: UInt64((duration + 0.35) * 1_000_000_000))
                    guard !Task.isCancelled else { break }
                    offset = 0
                }
            }
        }
    }
}

struct InteractiveVolumeBar: View {
    @State private var observer = SystemVolumeObserver()
    @State private var isDragging = false
    @State private var dragStartVolume: Float = 0.5
    @State private var dragVolume: Float = 0.5
    @State private var pendingHardwareVolume: Float?

    private var displayedVolume: Double {
        Double(isDragging ? dragVolume : observer.volume)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                let next = max(0, observer.volume - 0.08)
                pendingHardwareVolume = next
                Haptics.selection()
            } label: {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(isDragging ? 0.92 : 0.56))
                    .scaleEffect(isDragging && displayedVolume <= 0.02 ? 1.14 : 1.0)
                    .frame(width: 24, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Decrease Volume")

            GeometryReader { geo in
                let totalWidth = max(10, geo.size.width)
                let fillWidth = totalWidth * min(1.0, max(0.0, displayedVolume))
                let barHeight: CGFloat = isDragging ? 12.0 : 7.0

                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(isDragging ? 0.28 : 0.22))
                        .frame(width: totalWidth, height: barHeight)

                    Rectangle()
                        .fill(Color.white.opacity(isDragging ? 1.0 : 0.84))
                        .frame(width: max(0, fillWidth), height: barHeight)
                }
                .clipShape(Capsule())
                .frame(width: totalWidth, height: barHeight)
                .frame(height: 32)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                isDragging = true
                                let touchRatio = Float(max(0, min(totalWidth, gesture.startLocation.x)) / totalWidth)
                                if abs(touchRatio - observer.volume) < 0.20 {
                                    dragStartVolume = observer.volume
                                } else {
                                    dragStartVolume = touchRatio
                                }
                                dragVolume = dragStartVolume
                                pendingHardwareVolume = dragStartVolume
                                Haptics.selection()
                            }
                            let delta = Float(gesture.translation.width / totalWidth)
                            let ratio = min(1.0, max(0.0, dragStartVolume + delta))
                            dragVolume = ratio
                            pendingHardwareVolume = ratio
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.20, dampingFraction: 0.82)) {
                                isDragging = false
                            }
                        }
                )
                .animation(.spring(response: 0.16, dampingFraction: 0.80), value: isDragging)
            }
            .frame(height: 32)

            Button {
                let next = min(1, observer.volume + 0.08)
                pendingHardwareVolume = next
                Haptics.selection()
            } label: {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(isDragging ? 0.92 : 0.56))
                    .scaleEffect(isDragging && displayedVolume >= 0.98 ? 1.14 : 1.0)
                    .frame(width: 26, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Increase Volume")
        }
        .scaleEffect(isDragging ? 1.016 : 1.0)
        .animation(.spring(response: 0.16, dampingFraction: 0.80), value: isDragging)
        .background(
            HiddenHardwareVolumeBridge(targetVolume: $pendingHardwareVolume)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        )
    }
}

// MARK: - Legacy Hardware System Volume Slider (Kept for Compatibility)

struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let volumeView = MPVolumeView(frame: .zero)
        volumeView.setVolumeThumbImage(createThumbImage(), for: .normal)
        volumeView.setMinimumVolumeSliderImage(createTrackImage(color: UIColor.white.withAlphaComponent(0.92)), for: .normal)
        volumeView.setMaximumVolumeSliderImage(createTrackImage(color: UIColor.white.withAlphaComponent(0.24)), for: .normal)
        return volumeView
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}

    private func createThumbImage() -> UIImage {
        let size = CGSize(width: 12, height: 12)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            ctx.cgContext.setFillColor(UIColor.white.cgColor)
            ctx.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
    }

    private func createTrackImage(color: UIColor) -> UIImage {
        let size = CGSize(width: 6, height: 4)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            ctx.cgContext.setFillColor(color.cgColor)
            let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2)
            ctx.cgContext.addPath(path.cgPath)
            ctx.cgContext.fillPath()
        }
        return img.resizableImage(withCapInsets: UIEdgeInsets(top: 2, left: 3, bottom: 2, right: 3))
    }
}

// MARK: - Apple Music Knobless Expanding Scrubber with Vertical Precision & A–B Loop Markers

struct CustomInteractiveScrubber: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    var loopStart: TimeInterval? = nil
    var loopEnd: TimeInterval? = nil
    let onSeek: (TimeInterval) -> Void
    var onScrubbingChanged: ((TimeInterval?) -> Void)? = nil
    var onScrubRateChanged: ((String?) -> Void)? = nil

    @State private var isDragging: Bool = false
    @State private var dragAnchorTime: TimeInterval = 0
    @State private var lastDragTranslationX: CGFloat = 0
    @State private var dragTime: TimeInterval = 0
    @State private var pendingSeekTime: TimeInterval? = nil
    @State private var activeSensitivityFactor: Double = 1.0

    private var displayTime: TimeInterval {
        if isDragging {
            return dragTime
        }
        if let pending = pendingSeekTime {
            return pending
        }
        return currentTime
    }

    private var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, displayTime / duration))
    }

    private func sensitivityInfo(for verticalDistance: CGFloat) -> (factor: Double, label: String?) {
        let absY = abs(verticalDistance)
        if absY < 38 {
            return (1.0, nil)
        } else if absY < 78 {
            return (0.5, "Half-Speed Scrubbing")
        } else if absY < 118 {
            return (0.25, "Quarter-Speed Scrubbing")
        } else {
            return (0.1, "Fine Scrubbing")
        }
    }

    var body: some View {
        GeometryReader { geo in
            let totalWidth = max(10, geo.size.width)
            let currentWidth = totalWidth * progress
            let barHeight: CGFloat = isDragging ? 11.5 : 7.0
            let safeDuration = max(1, duration)

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.white.opacity(isDragging ? 0.28 : 0.22))
                    .frame(width: totalWidth, height: barHeight)

                // A–B Section Loop Highlight Overlay
                if let start = loopStart, duration > 0 {
                    let startRatio = min(1.0, max(0.0, start / safeDuration))
                    let endRatio = min(1.0, max(startRatio, (loopEnd ?? currentTime) / safeDuration))
                    let loopX = totalWidth * startRatio
                    let loopW = max(3, totalWidth * (endRatio - startRatio))

                    Rectangle()
                        .fill(AuricTheme.hiResGold.opacity(isDragging ? 0.55 : 0.42))
                        .frame(width: loopW, height: barHeight)
                        .offset(x: loopX)
                }

                Rectangle()
                    .fill(Color.white.opacity(isDragging ? 1.0 : 0.84))
                    .frame(width: max(0, currentWidth), height: barHeight)
            }
            .clipShape(Capsule())
            .frame(width: totalWidth, height: barHeight)
            .frame(height: 28)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            pendingSeekTime = nil
                            let touchRatio = Double(max(0, min(totalWidth, gesture.startLocation.x)) / totalWidth)
                            let currentRatio = min(1.0, max(0.0, currentTime / safeDuration))
                            if abs(touchRatio - currentRatio) < 0.16 {
                                dragAnchorTime = currentTime
                            } else {
                                dragAnchorTime = touchRatio * safeDuration
                            }
                            lastDragTranslationX = 0
                            activeSensitivityFactor = 1.0
                            dragTime = dragAnchorTime
                            onScrubbingChanged?(dragTime)
                            onScrubRateChanged?(nil)
                            Haptics.selection()
                        }

                        let (factor, rateLabel) = sensitivityInfo(for: gesture.translation.height)
                        if factor != activeSensitivityFactor {
                            activeSensitivityFactor = factor
                            onScrubRateChanged?(rateLabel)
                            Haptics.selection()
                        }

                        let incrementalDX = gesture.translation.width - lastDragTranslationX
                        lastDragTranslationX = gesture.translation.width
                        let deltaRatio = Double(incrementalDX / totalWidth) * factor
                        let newTime = min(safeDuration, max(0, dragAnchorTime + deltaRatio * safeDuration))
                        dragAnchorTime = newTime
                        dragTime = newTime
                        onScrubbingChanged?(dragTime)
                    }
                    .onEnded { _ in
                        let target = dragTime
                        pendingSeekTime = target
                        Haptics.selection()
                        onSeek(target)
                        onScrubbingChanged?(nil)
                        onScrubRateChanged?(nil)
                        withAnimation(.spring(response: 0.18, dampingFraction: 0.82)) {
                            isDragging = false
                        }
                    }
            )
            .onChange(of: currentTime) { _, newValue in
                if let pending = pendingSeekTime, abs(newValue - pending) < 0.45 {
                    pendingSeekTime = nil
                }
            }
            .scaleEffect(x: isDragging ? 1.012 : 1.0, y: 1.0)
            .animation(.spring(response: 0.16, dampingFraction: 0.80), value: isDragging)
        }
        .frame(height: 28)
    }
}

// MARK: - AirPlay & Audio Output Route Picker Button

struct AirPlayRoutePickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.tintColor = UIColor.white.withAlphaComponent(0.68)
        picker.activeTintColor = UIColor(red: 0.980, green: 0.141, blue: 0.235, alpha: 1.0)
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - Natural Artwork-Aware Now Playing Backdrop

struct DynamicArtworkBackdropView: View {
    let palette: ArtworkPalette
    var artworkKey: String?
    var isPlaying: Bool = false
    var audioLevel: Float = 0.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("auric.nowPlayingBackdropStyle") private var backdropStyleRaw: String = NowPlayingBackdropStyle.dynamicMesh.rawValue
    @State private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var backdropStyle: NowPlayingBackdropStyle {
        NowPlayingBackdropStyle(rawValue: backdropStyleRaw) ?? .dynamicMesh
    }

    private var shouldAnimate: Bool {
        backdropStyle == .dynamicMesh && isPlaying && !reduceMotion && !isLowPowerMode && scenePhase == .active
    }

    var body: some View {
        ZStack {
            if backdropStyle == .oledDark {
                Color(red: 0.03, green: 0.03, blue: 0.04)

                LinearGradient(
                    colors: [
                        palette.backgroundTop.opacity(0.32),
                        Color(red: 0.04, green: 0.04, blue: 0.05),
                        Color.black
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                palette.backgroundBottom

                if backdropStyle == .dynamicMesh {
                    TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !shouldAnimate)) { timeline in
                        let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0
                        let dx = Float(sin(t * 0.22) * 0.14)
                        let dy = Float(cos(t * 0.17) * 0.14)

                        if #available(iOS 18.0, *) {
                            MeshGradient(
                                width: 3,
                                height: 3,
                                points: [
                                    .init(0.0, 0.0), .init(0.5 + dx * 0.35, 0.0), .init(1.0, 0.0),
                                    .init(0.0, 0.5 + dy * 0.35), .init(0.5 + dx, 0.5 + dy), .init(1.0, 0.5 - dy * 0.35),
                                    .init(0.0, 1.0), .init(0.5 - dx * 0.35, 1.0), .init(1.0, 1.0)
                                ],
                                colors: [
                                    palette.backgroundTop, palette.primary.opacity(0.72), palette.backgroundTop,
                                    palette.secondary.opacity(0.84), palette.backgroundTop.opacity(0.92), palette.secondary.opacity(0.76),
                                    palette.backgroundBottom, palette.backgroundBottom.opacity(0.96), palette.backgroundBottom
                                ]
                            )
                        } else {
                            LinearGradient(
                                colors: [
                                    palette.backgroundTop,
                                    palette.secondary.opacity(0.85),
                                    palette.backgroundBottom
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }
                } else {
                    LinearGradient(
                        colors: [
                            palette.backgroundTop,
                            palette.secondary.opacity(0.80),
                            palette.backgroundBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

                // Static GPU-cached blurred artwork layer (never re-rasterized on animation ticks)
                if let artworkKey, !artworkKey.isEmpty {
                    ArtworkImageView(
                        artworkKey: artworkKey,
                        cornerRadius: 0,
                        showPlaceholderIcon: false,
                        showBorder: false
                    )
                    .blur(radius: 68)
                    .scaleEffect(1.38)
                    .opacity(backdropStyle == .softArtworkBlur ? 0.64 : 0.54)
                    .saturation(1.22)
                    .drawingGroup()
                }

                // Subtle deep atmospheric gradient in the lower control deck for crisp white contrast without grey muddiness
                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.06), location: 0.0),
                        .init(color: Color.black.opacity(0.14), location: 0.48),
                        .init(color: palette.backgroundBottom.opacity(0.78), location: 0.72),
                        .init(color: Color.black.opacity(0.32), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.75), value: palette)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

// MARK: - Apple Settings Rounded SF Symbol Medallion

struct AuricSettingsIconBadge: View {
    let systemName: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color.gradient)
                .frame(width: 29, height: 29)
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

// MARK: - Folder Document Picker Wrapper

struct FolderDocumentPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onFolderPicked: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: FolderDocumentPicker

        init(_ parent: FolderDocumentPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let first = urls.first else { return }
            parent.onFolderPicked(first)
            parent.dismiss()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}

// MARK: - M3U / M3U8 File Picker Wrapper

struct M3UDocumentPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onFilePicked: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let m3uType = UTType(filenameExtension: "m3u") ?? .plainText
        let m3u8Type = UTType(filenameExtension: "m3u8") ?? .plainText
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [m3uType, m3u8Type, .plainText], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: M3UDocumentPicker

        init(_ parent: M3UDocumentPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let first = urls.first else { return }
            parent.onFilePicked(first)
            parent.dismiss()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}

// MARK: - Interactive 1:1 Square Picture Cropper & Playlist Artwork Editor

struct CroppableCoverImageItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct PlaylistCoverCropperSheet: View {
    let sourceImage: UIImage
    let onCropConfirmed: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var zoomScale: CGFloat = 1.0
    @State private var committedZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var committedPanOffset: CGSize = .zero
    @State private var isInteracting: Bool = false

    private var orientedImage: UIImage {
        Self.normalizedImage(sourceImage)
    }

    private func clampedOffset(
        _ proposed: CGSize,
        viewportSize: CGFloat,
        imageSize: CGSize,
        zoom: CGFloat
    ) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, viewportSize > 0 else { return .zero }
        let baseScale = max(viewportSize / imageSize.width, viewportSize / imageSize.height)
        let displayedW = imageSize.width * baseScale * zoom
        let displayedH = imageSize.height * baseScale * zoom
        let maxOffsetX = max(0, (displayedW - viewportSize) / 2)
        let maxOffsetY = max(0, (displayedH - viewportSize) / 2)
        return CGSize(
            width: min(maxOffsetX, max(-maxOffsetX, proposed.width)),
            height: min(maxOffsetY, max(-maxOffsetY, proposed.height))
        )
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let viewportSize = min(geo.size.width - 40, min(geo.size.height * 0.62, 360))
                let activeImage = orientedImage
                let imgSize = activeImage.size
                let baseScale = max(
                    viewportSize / max(1, imgSize.width),
                    viewportSize / max(1, imgSize.height)
                )
                let dispW = imgSize.width * baseScale * zoomScale
                let dispH = imgSize.height * baseScale * zoomScale

                VStack(spacing: 24) {
                    Spacer(minLength: 8)

                    Text("Move and Scale")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))

                    // Interactive 1:1 Square Crop Canvas
                    ZStack {
                        Color.black

                        Image(uiImage: activeImage)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: dispW, height: dispH)
                            .offset(panOffset)

                        if isInteracting {
                            CropGridOverlayView()
                                .frame(width: viewportSize, height: viewportSize)
                                .opacity(0.75)
                                .allowsHitTesting(false)
                        }

                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.92), lineWidth: 1.5)
                            .frame(width: viewportSize, height: viewportSize)
                            .allowsHitTesting(false)
                    }
                    .frame(width: viewportSize, height: viewportSize)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: Color.black.opacity(0.48), radius: 22, x: 0, y: 10)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                isInteracting = true
                                let raw = CGSize(
                                    width: committedPanOffset.width + value.translation.width,
                                    height: committedPanOffset.height + value.translation.height
                                )
                                panOffset = clampedOffset(
                                    raw,
                                    viewportSize: viewportSize,
                                    imageSize: imgSize,
                                    zoom: zoomScale
                                )
                            }
                            .onEnded { _ in
                                committedPanOffset = panOffset
                                withAnimation(.easeOut(duration: 0.2)) {
                                    isInteracting = false
                                }
                            }
                            .simultaneously(
                                with: MagnificationGesture()
                                    .onChanged { scale in
                                        isInteracting = true
                                        let nextZoom = min(4.0, max(1.0, committedZoomScale * scale))
                                        zoomScale = nextZoom
                                        panOffset = clampedOffset(
                                            panOffset,
                                            viewportSize: viewportSize,
                                            imageSize: imgSize,
                                            zoom: nextZoom
                                        )
                                    }
                                    .onEnded { _ in
                                        committedZoomScale = zoomScale
                                        committedPanOffset = panOffset
                                        withAnimation(.easeOut(duration: 0.2)) {
                                            isInteracting = false
                                        }
                                    }
                            )
                    )

                    // Simple Zoom Slider
                    HStack(spacing: 12) {
                        Image(systemName: "minus.magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.66))

                        Slider(
                            value: Binding(
                                get: { zoomScale },
                                set: { newZoom in
                                    zoomScale = newZoom
                                    committedZoomScale = newZoom
                                    panOffset = clampedOffset(
                                        panOffset,
                                        viewportSize: viewportSize,
                                        imageSize: imgSize,
                                        zoom: newZoom
                                    )
                                    committedPanOffset = panOffset
                                }
                            ),
                            in: 1.0 ... 4.0
                        )
                        .tint(AuricTheme.appleMusicRed)

                        Image(systemName: "plus.magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.66))
                    }
                    .padding(.horizontal, 32)

                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.06, green: 0.06, blue: 0.08).ignoresSafeArea())
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .foregroundStyle(.white)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            Haptics.success()
                            if let data = Self.renderCroppedSquareJPEG(
                                image: activeImage,
                                viewportSize: viewportSize,
                                zoomScale: zoomScale,
                                panOffset: panOffset
                            ) {
                                onCropConfirmed(data)
                            }
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                }
            }
            .navigationTitle("Crop Artwork")
            .navigationBarTitleDisplayMode(.inline)
            .preferredColorScheme(.dark)
        }
        .auricSheetPresentation()
    }

    static func normalizedImage(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up { return image }
        let srcSize = image.size
        guard srcSize.width > 0, srcSize.height > 0 else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: srcSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: srcSize))
        }
    }

    static func renderCroppedSquareJPEG(
        image: UIImage,
        viewportSize: CGFloat,
        zoomScale: CGFloat,
        panOffset: CGSize
    ) -> Data? {
        let outputDimension: CGFloat = 1200
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0, viewportSize > 0 else {
            return image.jpegData(compressionQuality: 0.90)
        }

        let ratioToOutput = outputDimension / viewportSize
        let baseScale = max(viewportSize / imgSize.width, viewportSize / imgSize.height)
        let drawW = imgSize.width * baseScale * zoomScale * ratioToOutput
        let drawH = imgSize.height * baseScale * zoomScale * ratioToOutput
        let drawX = (outputDimension - drawW) / 2 + (panOffset.width * ratioToOutput)
        let drawY = (outputDimension - drawH) / 2 + (panOffset.height * ratioToOutput)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: outputDimension, height: outputDimension),
            format: format
        )
        let rendered = renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: outputDimension, height: outputDimension))
            image.draw(in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))
        }
        return rendered.jpegData(compressionQuality: 0.90)
    }
}

private struct CropGridOverlayView: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                for i in 1 ... 2 {
                    let x = w * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))

                    let y = h * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.65), lineWidth: 0.8)
        }
    }
}

struct PlaylistCoverEditorSection: View {
    @Binding var customArtworkKey: String?
    var fallbackMosaicKeys: [String]
    var playlistTitle: String
    var isSmartPlaylist: Bool = false

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showFileImporter: Bool = false
    @State private var croppableItem: CroppableCoverImageItem?

    var body: some View {
        HStack(spacing: 16) {
            PlaylistMosaicCoverView(
                artworkKeys: customArtworkKey.map { [$0] } ?? fallbackMosaicKeys,
                cornerRadius: 14,
                isSmartPlaylist: isSmartPlaylist
            )
            .frame(width: 88, height: 88)
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Choose Photo...", systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                }

                Button {
                    Haptics.selection()
                    showFileImporter = true
                } label: {
                    Label("Choose from Files...", systemImage: "folder")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if customArtworkKey != nil {
                    Button(role: .destructive) {
                        Haptics.selection()
                        customArtworkKey = nil
                    } label: {
                        Label("Restore Default Artwork", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    await MainActor.run {
                        selectedPhotoItem = nil
                        croppableItem = CroppableCoverImageItem(image: uiImage)
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
            }
            if let data = try? Data(contentsOf: url),
               let uiImage = UIImage(data: data) {
                croppableItem = CroppableCoverImageItem(image: uiImage)
            }
        }
        .sheet(item: $croppableItem) { item in
            PlaylistCoverCropperSheet(sourceImage: item.image) { croppedData in
                Task {
                    if let key = await ArtworkCache.shared.storeArtworkData(croppedData) {
                        await MainActor.run {
                            customArtworkKey = key
                            Haptics.success()
                        }
                    }
                }
            }
        }
    }
}

