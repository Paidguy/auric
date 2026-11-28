import AVKit
import MediaPlayer
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Auric Design Tokens

enum AuricTheme {
    static let accent = Color("AccentColor")
    static let appleMusicRed = Color(red: 0.98, green: 0.176, blue: 0.282) // #FA2D48
    static let defaultPinkRed = appleMusicRed
    static let hiResGold = Color(red: 0.95, green: 0.78, blue: 0.32)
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
    var scaleAmount: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.74), value: configuration.isPressed)
    }
}

// MARK: - Adaptive Liquid Glass Surface Modifiers (iOS 26 Native + iOS 17–25 Material Fallback)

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
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
            )
    }
}

struct AuricGlassCapsuleModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: .capsule)
        } else {
            fallbackCapsule(content)
        }
        #else
        fallbackCapsule(content)
        #endif
    }

    private func fallbackCapsule(_ content: Content) -> some View {
        content
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 6)
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
    }
}

extension View {
    func auricGlassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(AuricTranslucentCardModifier(cornerRadius: cornerRadius))
    }

    func auricGlassCapsule() -> some View {
        modifier(AuricGlassCapsuleModifier())
    }
}

// MARK: - Artwork Image View

struct ArtworkImageView: View {
    let artworkKey: String?
    var cornerRadius: CGFloat = 10
    var fullResolution: Bool = false
    var showShadow: Bool = false

    @State private var loadedImage: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color(uiColor: .secondarySystemFill))

            if let image = loadedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: max(16, min(38, cornerRadius * 1.4)), weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.55))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
        )
        .shadow(
            color: showShadow ? Color.black.opacity(0.32) : .clear,
            radius: showShadow ? 22 : 0,
            x: 0,
            y: showShadow ? 12 : 0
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
                                AuricTheme.appleMusicRed.opacity(0.82),
                                Color(red: 0.42, green: 0.10, blue: 0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: isSmartPlaylist ? "sparkles" : "music.note.list")
                            .font(.system(size: max(22, geo.size.width * 0.34), weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
            )
        }
    }
}

// MARK: - Subtle Apple Music Lossless Quality Pill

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
                    .foregroundStyle(isHiRes ? AuricTheme.hiResGold : .white.opacity(0.8))

                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.white.opacity(0.14))
            )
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

// MARK: - Apple Music Expanding Pill Scrubber

struct CustomInteractiveScrubber: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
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
            let barHeight: CGFloat = isDragging ? 9 : 6

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: totalWidth, height: barHeight)

                Capsule()
                    .fill(Color.white.opacity(isDragging ? 1.0 : 0.78))
                    .frame(width: max(barHeight, currentWidth), height: barHeight)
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
                    }
                    .onEnded { _ in
                        Haptics.selection()
                        onSeek(dragTime)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                            isDragging = false
                        }
                    }
            )
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isDragging)
        }
        .frame(height: 34)
    }
}

// MARK: - AirPlay & Audio Output Route Picker Button

struct AirPlayRoutePickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.tintColor = UIColor.white.withAlphaComponent(0.78)
        picker.activeTintColor = UIColor(red: 0.98, green: 0.176, blue: 0.282, alpha: 1.0)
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
            let dx = Float(sin(t * 0.30) * 0.10)
            let dy = Float(cos(t * 0.24) * 0.10)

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
                            palette.backgroundTop, palette.primary.opacity(0.62), palette.backgroundTop,
                            palette.secondary.opacity(0.52), palette.primary.opacity(0.42), palette.backgroundBottom,
                            palette.backgroundBottom, palette.secondary.opacity(0.28), Color.black
                        ]
                    )
                } else {
                    LinearGradient(
                        colors: [
                            palette.primary.opacity(0.6),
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
                        .blur(radius: 76)
                        .scaleEffect(1.3)
                        .opacity(0.28)
                }

                Color.black.opacity(0.36)
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.7), value: palette)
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
