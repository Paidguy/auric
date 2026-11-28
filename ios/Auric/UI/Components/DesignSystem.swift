import AVKit
import MediaPlayer
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Auric Design Tokens & Expanded Customisation Enums

enum AuricTheme {
    static let accent = Color("AccentColor")
    static let appleMusicRed = Color(red: 0.98, green: 0.176, blue: 0.282) // #FA2D48
    static let mornyeSage = Color(red: 0.98, green: 0.176, blue: 0.282) // Unified Apple Music Red
    static let mornyeCharcoal = Color(red: 0.11, green: 0.11, blue: 0.118) // #1C1C1E iOS Secondary Grouped Background
    static let defaultPinkRed = Color(red: 0.98, green: 0.176, blue: 0.282)
    static let hiResGold = Color(red: 0.95, green: 0.78, blue: 0.32)
    static let bitPerfectGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
}

enum AppAccentColor: String, CaseIterable, Identifiable, Codable, Sendable {
    case crimson = "Apple Music Red"
    case mornyeSage = "Studio Sage Green"
    case gold = "Reference Gold"
    case cyan = "Cyber Cyan"
    case purple = "Velvet Violet"
    case coral = "Sunset Coral"
    case emerald = "Emerald Master"
    case cobalt = "Cobalt Blue"
    case slate = "Monochrome Silver"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var color: Color {
        switch self {
        case .crimson: return Color(red: 0.98, green: 0.176, blue: 0.282)
        case .mornyeSage: return Color(red: 0.608, green: 0.906, blue: 0.659)
        case .gold: return Color(red: 0.96, green: 0.72, blue: 0.19)
        case .cyan: return Color(red: 0.0, green: 0.78, blue: 0.85)
        case .purple: return Color(red: 0.68, green: 0.32, blue: 0.88)
        case .coral: return Color(red: 1.0, green: 0.42, blue: 0.42)
        case .emerald: return Color(red: 0.20, green: 0.84, blue: 0.56)
        case .cobalt: return Color(red: 0.23, green: 0.51, blue: 0.96)
        case .slate: return Color(red: 0.88, green: 0.89, blue: 0.93)
        }
    }
}

enum ArtworkMotionStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case livingVinyl = "Living Vinyl Sleeve"
    case breathingShimmer = "Breathing Glow & Shimmer"
    case turntablePlatter = "Studio Turntable Platter"
    case sidecarLoop = "Sidecar Motion Loop"
    case staticClassic = "Static Classic"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var subtitle: String {
        switch self {
        case .livingVinyl: return "Vinyl disc slides out and spins during playback"
        case .breathingShimmer: return "Rhythmic ambient aura glow with specular light sweep"
        case .turntablePlatter: return "Full spinning record platter with precision label"
        case .sidecarLoop: return "Seamless video or GIF loop from music folder"
        case .staticClassic: return "Clean static album cover art"
        }
    }
}

enum ArtworkCornerStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case sharp = "Sharp Studio (6pt)"
    case standard = "Standard (18pt)"
    case rounded = "Soft Rounded (28pt)"
    case circle = "Circular Platter"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var cornerRadius: CGFloat {
        switch self {
        case .sharp: return 6
        case .standard: return 18
        case .rounded: return 28
        case .circle: return 165
        }
    }
}

enum NowPlayingLayoutStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case classicStudio = "Classic Studio"
    case audiophileConsole = "Audiophile Console"
    case minimalistCanvas = "Minimalist Canvas"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var subtitle: String {
        switch self {
        case .classicStudio: return "Balanced cover, lyrics preview, scrubber & full transport"
        case .audiophileConsole: return "Live DAC signal path telemetry bar & technical readout"
        case .minimalistCanvas: return "Expanded artwork with distraction-free controls"
        }
    }
}

enum NowPlayingBackdropStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case fluidMesh = "Fluid Mesh"
    case deepObsidian = "Deep Obsidian"
    case frostedGlass = "Frosted Glass"
    case oledPitchBlack = "True OLED Pitch Black"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum ScrubberStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case expandingPill = "Expanding Pill Bar"
    case waveformSeekbar = "Dynamic Waveform"
    case precisionHairline = "Precision Hairline"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum VisualizerStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case off = "Off"
    case spectrumBars = "24-Band Spectrum"
    case harmonicWave = "Harmonic Sine Wave"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum LibraryDensity: String, CaseIterable, Identifiable, Codable, Sendable {
    case compact = "Compact"
    case comfortable = "Comfortable"
    case spacious = "Spacious"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var rowVerticalPadding: CGFloat {
        switch self {
        case .compact: return 2
        case .comfortable: return 5
        case .spacious: return 9
        }
    }

    var artworkSize: CGFloat {
        switch self {
        case .compact: return 40
        case .comfortable: return 48
        case .spacious: return 56
        }
    }
}

enum AlbumGridColumns: Int, CaseIterable, Identifiable, Codable, Sendable {
    case two = 2
    case three = 3

    var id: Int { rawValue }
    var displayName: String {
        switch self {
        case .two: return "2 Columns (Large Art)"
        case .three: return "3 Columns (Dense Catalog)"
        }
    }
}

enum MiniPlayerStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case floatingPill = "Floating Glass Pill"
    case compactMinimal = "Compact Minimal"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum LyricsAlignment: String, CaseIterable, Identifiable, Codable, Sendable {
    case leading = "Left Aligned"
    case center = "Centered"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum HapticIntensity: String, CaseIterable, Identifiable, Codable, Sendable {
    case full = "Full"
    case subtle = "Subtle"
    case off = "Off"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "System"
    case dark = "Dark Studio"
    case oledBlack = "True OLED Black"
    case light = "Light Studio"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark, .oledBlack: return .dark
        case .light: return .light
        }
    }
}

// MARK: - Responsive Spring Button Style

struct ScaleTouchButtonStyle: ButtonStyle {
    var scaleAmount: CGFloat = 0.90

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - Glass & Material Modifiers (iOS 17-26 Adaptive)

struct AuricTranslucentCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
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
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
    }
}

extension View {
    func auricGlassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(AuricTranslucentCardModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Artwork Image View

struct ArtworkImageView: View {
    let artworkKey: String?
    var cornerRadius: CGFloat = 12
    var fullResolution: Bool = false
    var showShadow: Bool = false

    @State private var loadedImage: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.18, green: 0.15, blue: 0.22),
                            Color(red: 0.10, green: 0.09, blue: 0.13)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let image = loadedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                Image(systemName: "waveform.circle")
                    .font(.system(size: max(16, min(42, cornerRadius * 1.15)), weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.55))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(
            color: showShadow ? Color.black.opacity(0.38) : .clear,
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
    var cornerRadius: CGFloat = 14
    var isSmartPlaylist: Bool = false

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            ZStack(alignment: .bottomTrailing) {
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
                                isSmartPlaylist ? AuricTheme.hiResGold.opacity(0.8) : AuricTheme.defaultPinkRed.opacity(0.75),
                                Color(red: 0.20, green: 0.10, blue: 0.28)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: isSmartPlaylist ? "slider.horizontal.2.square.on.square" : "music.note.list")
                            .font(.system(size: max(22, geo.size.width * 0.34), weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                }

                if isSmartPlaylist {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
            )
        }
    }
}

// MARK: - Quality Badge View (Apple Music Lossless / Hi-Res Style)

struct QualityBadgeButton: View {
    let badgeText: String
    let isHiRes: Bool
    let isBitPerfect: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.lightImpact()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "waveform")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isBitPerfect ? AuricTheme.bitPerfectGreen : (isHiRes ? AuricTheme.hiResGold : .white.opacity(0.85)))

                Text(badgeText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))

                if isBitPerfect {
                    Circle()
                        .fill(AuricTheme.bitPerfectGreen)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.white.opacity(0.14))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(badgeText). \(isBitPerfect ? "Bit-perfect active." : "Tap to inspect signal path.")")
    }
}

// MARK: - Hardware System Volume Slider (MPVolumeView Wrapper with Zero Deprecation Warnings)

struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let volumeView = MPVolumeView(frame: .zero)
        volumeView.setVolumeThumbImage(createThumbImage(), for: .normal)
        volumeView.setMinimumVolumeSliderImage(createTrackImage(color: UIColor.white), for: .normal)
        volumeView.setMaximumVolumeSliderImage(createTrackImage(color: UIColor.white.withAlphaComponent(0.24)), for: .normal)
        return volumeView
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}

    private func createThumbImage() -> UIImage {
        let size = CGSize(width: 14, height: 14)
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

// MARK: - Multi-Mode Interactive Touch Scrubber (Expanding Pill / Waveform / Precision Hairline)

struct CustomInteractiveScrubber: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    let accentColor: Color
    var style: ScrubberStyle = .expandingPill
    var trackSeed: Int64 = 1
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging: Bool = false
    @State private var dragTime: TimeInterval = 0

    private var displayTime: TimeInterval {
        isDragging ? dragTime : currentTime
    }

    private var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, displayTime / duration))
    }

    var body: some View {
        GeometryReader { geo in
            let totalWidth = max(10, geo.size.width)
            let currentWidth = totalWidth * progress

            ZStack(alignment: .leading) {
                switch style {
                case .waveformSeekbar:
                    waveformBars(totalWidth: totalWidth)

                case .precisionHairline:
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.22))
                            .frame(width: totalWidth, height: isDragging ? 3 : 1.5)

                        Rectangle()
                            .fill(accentColor)
                            .frame(width: max(2, currentWidth), height: isDragging ? 3 : 1.5)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.white)
                            .frame(width: isDragging ? 14 : 9, height: isDragging ? 14 : 9)
                            .rotationEffect(.degrees(45))
                            .shadow(color: Color.black.opacity(0.4), radius: 3, x: 0, y: 1)
                            .offset(x: max(0, min(totalWidth - 10, currentWidth - 5)))
                    }

                case .expandingPill:
                    let barHeight: CGFloat = isDragging ? 9 : 5
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: totalWidth, height: barHeight)

                        Capsule()
                            .fill(isDragging ? accentColor : Color.white)
                            .frame(width: max(barHeight, currentWidth), height: barHeight)

                        Circle()
                            .fill(Color.white)
                            .frame(width: isDragging ? 18 : 11, height: isDragging ? 18 : 11)
                            .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
                            .offset(x: max(0, min(totalWidth - (isDragging ? 18 : 11), currentWidth - (isDragging ? 9 : 5.5))))
                    }
                }
            }
            .frame(height: 38)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            Haptics.selection()
                        }
                        let clampedX = max(0, min(totalWidth, gesture.location.x))
                        let ratio = clampedX / totalWidth
                        dragTime = ratio * max(1, duration)
                    }
                    .onEnded { _ in
                        Haptics.selection()
                        onSeek(dragTime)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            isDragging = false
                        }
                    }
            )
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isDragging)
        }
        .frame(height: 38)
    }

    private func waveformBars(totalWidth: CGFloat) -> some View {
        let barCount = 46
        let spacing: CGFloat = 3
        let barWidth = max(2, (totalWidth - CGFloat(barCount - 1) * spacing) / CGFloat(barCount))

        return HStack(alignment: .center, spacing: spacing) {
            ForEach(0 ..< barCount, id: \.self) { idx in
                let barFrac = Double(idx) / Double(max(1, barCount - 1))
                let isPlayed = barFrac <= progress
                let seedVal = Double((abs(Int(trackSeed)) + idx * 17) % 100) / 100.0
                let wave = 0.28 + 0.72 * abs(sin(Double(idx) * 0.42 + seedVal * 3.14))
                let height = CGFloat(wave) * (isDragging ? 28.0 : 22.0)

                Capsule()
                    .fill(isPlayed ? (isDragging ? accentColor : Color.white) : Color.white.opacity(0.22))
                    .frame(width: barWidth, height: max(4, height))
            }
        }
        .frame(width: totalWidth, height: 32)
    }
}

// MARK: - Real-Time Audio Spectrum Visualizer Overlay

struct LiveSpectrumVisualizerView: View {
    let isPlaying: Bool
    let style: VisualizerStyle
    let accentColor: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if style != .off {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying || reduceMotion)) { timeline in
                let t = isPlaying && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate : 0

                switch style {
                case .off:
                    EmptyView()
                case .spectrumBars:
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(0 ..< 24, id: \.self) { i in
                            let phase = t * 5.2 + Double(i) * 0.45
                            let amp = isPlaying ? (0.22 + 0.78 * abs(sin(phase) * cos(phase * 0.65))) : 0.15
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [accentColor, Color.white.opacity(0.75)],
                                        startPoint: .bottom,
                                        endPoint: .top
                                    )
                                )
                                .frame(width: 4, height: max(3, CGFloat(amp) * 24))
                        }
                    }
                    .frame(height: 26)

                case .harmonicWave:
                    Canvas { context, size in
                        var path = Path()
                        let midY = size.height / 2
                        let steps = 60
                        for step in 0 ... steps {
                            let x = size.width * CGFloat(step) / CGFloat(steps)
                            let norm = Double(step) / Double(steps)
                            let envelope = sin(norm * .pi)
                            let yOffset = isPlaying
                                ? sin(norm * 12.0 + t * 6.0) * cos(norm * 5.0 - t * 3.2) * envelope * Double(size.height * 0.44)
                                : 0
                            let pt = CGPoint(x: x, y: midY + CGFloat(yOffset))
                            if step == 0 {
                                path.move(to: pt)
                            } else {
                                path.addLine(to: pt)
                            }
                        }
                        context.stroke(
                            path,
                            with: .color(accentColor.opacity(0.88)),
                            lineWidth: 2.2
                        )
                    }
                    .frame(height: 26)
                }
            }
        }
    }
}

// MARK: - AirPlay & Audio Output Route Picker Button

struct AirPlayRoutePickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.tintColor = UIColor.white.withAlphaComponent(0.85)
        picker.activeTintColor = UIColor(red: 0.98, green: 0.18, blue: 0.33, alpha: 1.0)
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - Animated Dynamic Artwork Backdrop (Fluid Mesh / Deep Obsidian / Frosted Glass / True OLED Black)

struct DynamicArtworkBackdropView: View {
    let palette: ArtworkPalette
    var artworkKey: String?
    var isPlaying: Bool = false
    var style: NowPlayingBackdropStyle = .fluidMesh

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var shouldAnimate: Bool {
        isPlaying && !reduceMotion && !isLowPowerMode && scenePhase == .active
    }

    var body: some View {
        ZStack {
            switch style {
            case .oledPitchBlack:
                Color.black
                    .ignoresSafeArea()
                RadialGradient(
                    colors: [
                        palette.primary.opacity(0.16),
                        Color.black
                    ],
                    center: .top,
                    startRadius: 10,
                    endRadius: 340
                )
                .ignoresSafeArea()

            case .deepObsidian:
                Color(red: 0.04, green: 0.04, blue: 0.06)
                    .ignoresSafeArea()
                RadialGradient(
                    colors: [
                        palette.primary.opacity(0.38),
                        palette.backgroundTop.opacity(0.18),
                        Color.black.opacity(0.94)
                    ],
                    center: .top,
                    startRadius: 40,
                    endRadius: 520
                )
                .ignoresSafeArea()

            case .frostedGlass:
                Color.black.ignoresSafeArea()
                if let artworkKey {
                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                        .blur(radius: 72)
                        .scaleEffect(1.25)
                        .opacity(0.55)
                        .ignoresSafeArea()
                } else {
                    palette.primary.opacity(0.4).ignoresSafeArea()
                }
                Color.black.opacity(0.38).ignoresSafeArea()

            case .fluidMesh:
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !shouldAnimate)) { timeline in
                    let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0
                    let dx = Float(sin(t * 0.45) * 0.14)
                    let dy = Float(cos(t * 0.38) * 0.14)

                    ZStack {
                        if #available(iOS 18.0, *) {
                            MeshGradient(
                                width: 3,
                                height: 3,
                                points: [
                                    .init(0.0, 0.0), .init(0.5 + dx * 0.5, 0.0), .init(1.0, 0.0),
                                    .init(0.0, 0.5 + dy * 0.5), .init(0.5 + dx, 0.5 + dy), .init(1.0, 0.5 - dy * 0.5),
                                    .init(0.0, 1.0), .init(0.5 - dx * 0.5, 1.0), .init(1.0, 1.0)
                                ],
                                colors: [
                                    palette.backgroundTop, palette.primary.opacity(0.68), palette.backgroundTop,
                                    palette.secondary.opacity(0.58), palette.primary.opacity(0.45), palette.backgroundBottom,
                                    palette.backgroundBottom, palette.secondary.opacity(0.32), Color.black
                                ]
                            )
                        } else {
                            ZStack {
                                LinearGradient(
                                    colors: [
                                        palette.primary.opacity(0.65),
                                        palette.backgroundTop,
                                        palette.backgroundBottom,
                                        Color.black
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                if let artworkKey {
                                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                                        .blur(radius: 68)
                                        .opacity(0.42)
                                }
                            }
                        }

                        Color.black.opacity(0.34)
                    }
                }
                .ignoresSafeArea()
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: palette)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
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

// MARK: - JSON Backup Document Picker Wrapper

struct JSONBackupDocumentPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onFilePicked: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: JSONBackupDocumentPicker

        init(_ parent: JSONBackupDocumentPicker) {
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
