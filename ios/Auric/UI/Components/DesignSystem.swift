import AVKit
import MediaPlayer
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

// MARK: - Hardware System Volume Slider (MPVolumeView Wrapper)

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

// MARK: - Apple Music Expanding Liquid Glass Scrubber

struct CustomInteractiveScrubber: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void
    var onScrubbingChanged: ((TimeInterval?) -> Void)? = nil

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
            let barHeight: CGFloat = isDragging ? 12 : 7

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(isDragging ? 0.28 : 0.22))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(isDragging ? 0.42 : 0.16),
                                        Color.white.opacity(0.04)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.6
                            )
                    )
                    .frame(width: totalWidth, height: barHeight)

                Capsule()
                    .fill(Color.white.opacity(isDragging ? 1.0 : 0.86))
                    .frame(width: max(barHeight, currentWidth), height: barHeight)
                    .shadow(color: Color.white.opacity(isDragging ? 0.35 : 0.0), radius: 6, x: 0, y: 0)
            }
            .frame(height: 34)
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
                        onScrubbingChanged?(dragTime)
                    }
                    .onEnded { _ in
                        Haptics.selection()
                        onSeek(dragTime)
                        onScrubbingChanged?(nil)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                            isDragging = false
                        }
                    }
            )
            .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isDragging)
        }
        .frame(height: 34)
    }
}

// MARK: - AirPlay & Audio Output Route Picker Button

struct AirPlayRoutePickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.tintColor = UIColor.white.withAlphaComponent(0.90)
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var shouldAnimate: Bool {
        isPlaying && !reduceMotion && !isLowPowerMode && scenePhase == .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !shouldAnimate)) { timeline in
            let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0
            let dx = Float(sin(t * 0.26) * 0.12)
            let dy = Float(cos(t * 0.21) * 0.12)

            ZStack {
                if #available(iOS 18.0, *) {
                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: [
                            .init(0.0, 0.0), .init(0.5 + dx * 0.4, 0.0), .init(1.0, 0.0),
                            .init(0.0, 0.5 + dy * 0.4), .init(0.5 + dx, 0.5 + dy), .init(1.0, 0.5 - dy * 0.4),
                            .init(0.0, 1.0), .init(0.5 - dx * 0.4, 1.0), .init(1.0, 1.0)
                        ],
                        colors: [
                            palette.backgroundTop, palette.primary.opacity(0.72), palette.backgroundTop,
                            palette.secondary.opacity(0.60), palette.primary.opacity(0.48), palette.backgroundBottom,
                            palette.backgroundBottom, palette.secondary.opacity(0.36), Color.black
                        ]
                    )
                } else {
                    LinearGradient(
                        colors: [
                            palette.primary.opacity(0.66),
                            palette.backgroundTop,
                            palette.backgroundBottom,
                            Color.black
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                if let artworkKey {
                    ArtworkImageView(artworkKey: artworkKey, cornerRadius: 0)
                        .blur(radius: 88)
                        .scaleEffect(1.36)
                        .opacity(0.34)
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.18),
                        Color.black.opacity(0.28),
                        Color.black.opacity(0.46)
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
