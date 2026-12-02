import SwiftUI

enum AuricTab: Hashable {
    case home
    case library
    case settings
    case search
}

@main
struct AuricApp: App {
    @State private var appState = AppState.shared

    var body: some Scene {
        WindowGroup {
            AuricRootTabView(appState: appState)
                .tint(AuricTheme.appleMusicRed)
                .preferredColorScheme(appState.appearanceMode.colorScheme)
                .onOpenURL { incomingURL in
                    appState.handleIncomingFileURL(incomingURL)
                }
        }
    }
}

struct AuricRootTabView: View {
    @Bindable var appState: AppState
    @State private var selectedTab: AuricTab = .home
    @Namespace private var nowPlayingNamespace

    private let nowPlayingTransitionID = "auricNowPlayingDock"

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                #if compiler(>=6.2)
                if #available(iOS 26.0, *) {
                    liquidGlassTabView
                } else {
                    legacyTabContainer
                }
                #else
                legacyTabContainer
                #endif
            }

            topHUDToastOverlay
                .padding(.top, 10)
                .padding(.horizontal, 18)
                .zIndex(50)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: appState.activeToast)
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: appState.audioEngine.playbackErrorBanner)
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: appState.scanProgress.isScanning)
        .onChange(of: appState.siriRequestedTab) { _, requestedTab in
            guard let requestedTab else { return }
            selectedTab = requestedTab
            appState.siriRequestedTab = nil
        }
        .sheet(item: $appState.siriNavigationAlbum) { album in
            NavigationStack {
                AlbumDetailView(album: album, appState: appState)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                appState.siriNavigationAlbum = nil
                            }
                            .fontWeight(.semibold)
                        }
                    }
            }
            .auricSheetPresentation()
        }
        .sheet(item: $appState.siriNavigationArtist) { artist in
            NavigationStack {
                ArtistDetailView(artist: artist, appState: appState)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") {
                                appState.siriNavigationArtist = nil
                            }
                            .foregroundStyle(.white)
                        }
                    }
            }
            .auricSheetPresentation()
        }
        .sheet(
            isPresented: Binding(
                get: { appState.siriNavigationPlaylistId != nil },
                set: { if !$0 { appState.siriNavigationPlaylistId = nil } }
            )
        ) {
            if let playlistId = appState.siriNavigationPlaylistId {
                NavigationStack {
                    PlaylistDetailView(playlistId: playlistId, appState: appState)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") {
                                    appState.siriNavigationPlaylistId = nil
                                }
                                .fontWeight(.semibold)
                            }
                        }
                }
                .auricSheetPresentation()
            }
        }
        .fullScreenCover(isPresented: $appState.isNowPlayingPresented) {
            if #available(iOS 18.0, *) {
                NowPlayingView(appState: appState)
                    .navigationTransition(.zoom(sourceID: nowPlayingTransitionID, in: nowPlayingNamespace))
            } else {
                NowPlayingView(appState: appState)
            }
        }
    }

    @ViewBuilder
    private var topHUDToastOverlay: some View {
        if let errorText = appState.audioEngine.playbackErrorBanner, !errorText.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text(errorText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Spacer(minLength: 4)

                Button {
                    appState.audioEngine.playbackErrorBanner = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Error")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .auricGlassCapsule()
            .transition(.move(edge: .top).combined(with: .opacity))
        } else if let toast = appState.activeToast {
            HStack(spacing: 10) {
                Image(systemName: toast.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(toast.isError ? .orange : AuricTheme.appleMusicRed)

                Text(toast.message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let undoTitle = toast.undoTitle, let undoAction = toast.undoAction {
                    Button {
                        Haptics.selection()
                        appState.dismissToast()
                        undoAction()
                    } label: {
                        Text(undoTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AuricTheme.appleMusicRed.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .auricGlassCapsule()
            .onTapGesture {
                if toast.undoAction == nil {
                    appState.dismissToast()
                }
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        } else if appState.scanProgress.isScanning && appState.scanProgress.totalDiscovered > 0 {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)

                Text("Scanning \(appState.scanProgress.scannedFiles) of \(appState.scanProgress.totalDiscovered)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .auricGlassCapsule()
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var liquidGlassTabView: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AuricTab.home) {
                HomeView(appState: appState)
            }

            Tab("Library", systemImage: "square.stack.fill", value: AuricTab.library) {
                LibraryView(appState: appState)
            }

            Tab("Settings", systemImage: "gearshape.fill", value: AuricTab.settings) {
                SettingsView(appState: appState)
            }

            // Dedicated Search role renders as the detached floating Liquid Glass search orb on iOS 26/27
            Tab("Search", systemImage: "magnifyingglass", value: AuricTab.search, role: .search) {
                SearchView(appState: appState)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            LiquidGlassMiniPlayerAccessory(engine: appState.audioEngine) {
                if appState.audioEngine.currentTrack != nil {
                    appState.isNowPlayingPresented = true
                }
            }
            .matchedTransitionSource(id: nowPlayingTransitionID, in: nowPlayingNamespace)
        }
    }
    #endif

    private var legacyTabContainer: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(appState: appState)
                    .tabItem {
                        Label("Home", systemImage: "house.fill")
                    }
                    .tag(AuricTab.home)

                LibraryView(appState: appState)
                    .tabItem {
                        Label("Library", systemImage: "square.stack.fill")
                    }
                    .tag(AuricTab.library)

                SearchView(appState: appState)
                    .tabItem {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .tag(AuricTab.search)

                SettingsView(appState: appState)
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(AuricTab.settings)
            }

            if appState.audioEngine.currentTrack != nil {
                if #available(iOS 18.0, *) {
                    MiniPlayerView(engine: appState.audioEngine) {
                        appState.isNowPlayingPresented = true
                    }
                    .matchedTransitionSource(id: nowPlayingTransitionID, in: nowPlayingNamespace)
                    .padding(.bottom, 56)
                } else {
                    MiniPlayerView(engine: appState.audioEngine) {
                        appState.isNowPlayingPresented = true
                    }
                    .padding(.bottom, 56)
                }
            }
        }
    }
}
