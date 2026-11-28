import SwiftUI

enum AuricTab: Hashable {
    case home
    case library
    case settings
    case search
}

@main
struct AuricApp: App {
    @State private var appState = AppState()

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
        .fullScreenCover(isPresented: $appState.isNowPlayingPresented) {
            if #available(iOS 18.0, *) {
                NowPlayingView(appState: appState)
                    .navigationTransition(.zoom(sourceID: nowPlayingTransitionID, in: nowPlayingNamespace))
            } else {
                NowPlayingView(appState: appState)
            }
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
