import AVFoundation
import AVKit
import MediaPlayer
import Observation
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

// MARK: - Responsive Spring Button Style

struct ScaleTouchButtonStyle: ButtonStyle {
    var scaleAmount: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: configuration.isPressed)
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
                HStack(spacing: 4) {
                    Text(title)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(title)
                .font(.title2.bold())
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
                        .font(.headline.weight(.semibold))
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
                        .font(.headline.weight(.semibold))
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

// MARK: - Artwork Image View (Strict Bounds-Safe Fill)

struct ArtworkImageView: View {
    let artworkKey: String?
    var cornerRadius: CGFloat = 10
    var fullResolution: Bool = false
    var showShadow: Bool = false

    @State private var loadedImage: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                ZStack {
                    Color(uiColor: .secondarySystemFill)

                    if let image = loadedImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: max(16, min(38, cornerRadius * 1.4)), weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.55))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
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
                    return
                }
                loadedImage = await ArtworkCache.shared.image(forKey: key, fullResolution: fullResolution)
            }
    }
}

// MARK: - 2x2 Mosaic Cover View for Playlists

struct PlaylistMosaicCoverView: View {
    let artworkKeys: [String]
    var cornerRadius: CGFloat = 12
    var isSmartPlaylist: Bool = false

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            ZStack {
                if artworkKeys.count >= 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ArtworkImageView(artworkKey: artworkKeys[0], cornerRadius: 0)
                                .frame(width: half, height: half)
                            ArtworkImageView(artworkKey: artworkKeys[1], cornerRadius: 0)
                                .frame(width: half, height: half)
                        }
                        HStack(spacing: 0) {
                            ArtworkImageView(artworkKey: artworkKeys[2], cornerRadius: 0)
                                .frame(width: half, height: half)
                            ArtworkImageView(artworkKey: artworkKeys[3], cornerRadius: 0)
                                .frame(width: half, height: half)
                        }
                    }
                } else if let first = artworkKeys.first {
                    ArtworkImageView(artworkKey: first, cornerRadius: cornerRadius)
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
                            .font(.system(size: max(22, geo.size.width * 0.34), weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
            }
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
            HStack(spacing: 5) {
                Image(systemName: "waveform")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isHiRes ? AuricTheme.hiResGold : .white.opacity(0.88))

                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .auricGlassCapsule(clear: true, interactive: true)
        }
        .buttonStyle(.plain)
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
                ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                    .blur(radius: 42)
                    .scaleEffect(1.3)
                    .opacity(0.24)
                    .blendMode(.softLight)
            }

            // Subtle atmospheric bloom in center-top
            RadialGradient(
                colors: [Color.white.opacity(0.24), Color.clear],
                center: .init(x: 0.65, y: 0.28),
                startRadius: 10,
                endRadius: 180
            )

            // Bottom subtle legibility vignette for artist list
            LinearGradient(
                colors: [Color.clear, Color.clear, Color.black.opacity(0.32)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Spacer()
                    Image(systemName: "waveform")
                        .font(.system(size: 11, weight: .bold))
                    Text("Auric")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.92))

                Spacer(minLength: 16)

                Text(title)
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.7)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: .infinity, alignment: .center)

                Spacer(minLength: 20)

                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(3)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .frame(width: 218, height: 282)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
        )
        .shadow(color: (gradientColors.first ?? .black).opacity(0.26), radius: 14, x: 0, y: 8)
    }
}

// MARK: - Apple Music Editorial Station Tile ("Stations for You")

struct EditorialStationCard: View {
    let title: String
    let subtitle: String
    let colors: [Color]
    var symbolName: String = "dot.radiowaves.left.and.right"
    var artworkKey: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Bold layered geometric prisms reminiscent of iOS 26/27 Apple Music station covers
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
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

                        RoundedRectangle(cornerRadius: 20, style: .continuous)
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
                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                        .opacity(0.20)
                        .blendMode(.overlay)
                }

                VStack {
                    HStack(spacing: 3) {
                        Spacer()
                        Image(systemName: "waveform")
                            .font(.system(size: 10, weight: .bold))
                        Text("Auric")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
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
            .frame(width: 156, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
            )
            .shadow(color: (colors.first ?? .black).opacity(0.22), radius: 10, x: 0, y: 5)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: 156, alignment: .leading)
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

// MARK: - Authentic Apple Music Transport Button Style (Circular Press Halo + Spring Bounce)

struct AppleMusicTransportButtonStyle: ButtonStyle {
    var haloDiameter: CGFloat = 58
    var scaleAmount: CGFloat = 0.84

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.0))
                .frame(width: haloDiameter, height: haloDiameter)
                .scaleEffect(configuration.isPressed ? 1.0 : 0.72)

            configuration.label
                .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
                .opacity(configuration.isPressed ? 0.92 : 1.0)
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - Apple Music Auto-Scrolling Overflow Marquee Text

struct AppleMusicMarqueeText: View {
    let text: String
    var font: Font = .system(size: 21, weight: .bold)
    var foregroundStyle: Color = .white
    var spacing: CGFloat = 44

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var containerWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var animationTask: Task<Void, Never>?

    private var shouldScroll: Bool {
        !reduceMotion && textWidth > containerWidth + 2 && containerWidth > 20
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
        HStack(spacing: 13) {
            Button {
                let next = max(0, observer.volume - 0.08)
                pendingHardwareVolume = next
                Haptics.selection()
            } label: {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(isDragging ? 0.94 : 0.56))
                    .scaleEffect(isDragging && displayedVolume <= 0.02 ? 1.14 : 1.0)
                    .frame(width: 20, height: 26)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Decrease Volume")

            GeometryReader { geo in
                let totalWidth = max(10, geo.size.width)
                let fillWidth = totalWidth * min(1.0, max(0.0, displayedVolume))
                let barHeight: CGFloat = isDragging ? 12 : 6.5

                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(isDragging ? 0.30 : 0.24))
                        .frame(width: totalWidth, height: barHeight)

                    Rectangle()
                        .fill(Color.white.opacity(isDragging ? 1.0 : 0.88))
                        .frame(width: max(0, fillWidth), height: barHeight)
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
                                let touchRatio = Float(max(0, min(totalWidth, gesture.startLocation.x)) / totalWidth)
                                if abs(touchRatio - observer.volume) < 0.22 {
                                    dragStartVolume = observer.volume
                                } else {
                                    dragStartVolume = touchRatio
                                }
                                dragVolume = dragStartVolume
                                Haptics.selection()
                            }
                            let delta = Float(gesture.translation.width / totalWidth)
                            let ratio = min(1.0, max(0.0, dragStartVolume + delta))
                            dragVolume = ratio
                            pendingHardwareVolume = ratio
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                isDragging = false
                            }
                        }
                )
                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isDragging)
            }
            .frame(height: 28)

            Button {
                let next = min(1, observer.volume + 0.08)
                pendingHardwareVolume = next
                Haptics.selection()
            } label: {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.white.opacity(isDragging ? 0.94 : 0.56))
                    .scaleEffect(isDragging && displayedVolume >= 0.98 ? 1.14 : 1.0)
                    .frame(width: 24, height: 26)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Increase Volume")
        }
        .scaleEffect(isDragging ? 1.018 : 1.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isDragging)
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
            let barHeight: CGFloat = isDragging ? 12 : 6.5
            let safeDuration = max(1, duration)

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.white.opacity(isDragging ? 0.30 : 0.25))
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
                    .fill(Color.white.opacity(isDragging ? 1.0 : 0.90))
                    .frame(width: max(0, currentWidth), height: barHeight)
            }
            .clipShape(Capsule())
            .frame(width: totalWidth, height: barHeight)
            .frame(height: 24)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            pendingSeekTime = nil
                            let touchRatio = Double(max(0, min(totalWidth, gesture.startLocation.x)) / totalWidth)
                            let currentRatio = min(1.0, max(0.0, currentTime / safeDuration))
                            if abs(touchRatio - currentRatio) < 0.18 {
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
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            isDragging = false
                        }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 220_000_000)
                            if pendingSeekTime == target {
                                pendingSeekTime = nil
                            }
                        }
                    }
            )
            .onChange(of: currentTime) { _, newValue in
                if let pending = pendingSeekTime, abs(newValue - pending) < 0.35 {
                    pendingSeekTime = nil
                }
            }
            .scaleEffect(x: isDragging ? 1.012 : 1.0, y: 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isDragging)
        }
        .frame(height: 24)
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
    @State private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var shouldAnimate: Bool {
        isPlaying && !reduceMotion && !isLowPowerMode && scenePhase == .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !shouldAnimate)) { timeline in
            let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0
            let energy = Double(min(0.35, max(0, audioLevel)))
            let dx = Float(sin(t * 0.24) * (0.10 + energy * 0.14))
            let dy = Float(cos(t * 0.19) * (0.10 + energy * 0.14))

            ZStack {
                palette.backgroundBottom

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

                if let artworkKey {
                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                        .blur(radius: 72)
                        .scaleEffect(1.38 + CGFloat(energy * 0.05))
                        .opacity(0.54)
                        .saturation(1.22)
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
