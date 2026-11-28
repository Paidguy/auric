import SwiftUI

@main
struct AuricApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            AuricRootTabView(appState: appState)
                .tint(appState.accentColor.color)
                .preferredColorScheme(appState.appearanceMode.colorScheme)
                .onOpenURL { incomingURL in
                    appState.handleIncomingFileURL(incomingURL)
                }
        }
    }
}

struct AuricRootTabView: View {
    @Bindable var appState: AppState

    var body: some View {
        Group {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                coreTabView
                    .tabBarMinimizeBehavior(.onScrollDown)
                    .tabViewBottomAccessory {
                        if appState.audioEngine.currentTrack != nil {
                            MiniPlayerView(engine: appState.audioEngine) {
                                appState.isNowPlayingPresented = true
                            }
                        }
                    }
            } else {
                legacyTabContainer
            }
            #else
            legacyTabContainer
            #endif
        }
        .fullScreenCover(isPresented: $appState.isNowPlayingPresented) {
            NowPlayingView(appState: appState)
        }
    }

    private var legacyTabContainer: some View {
        ZStack(alignment: .bottom) {
            coreTabView

            if appState.audioEngine.currentTrack != nil {
                MiniPlayerView(engine: appState.audioEngine) {
                    appState.isNowPlayingPresented = true
                }
                .padding(.bottom, 54)
            }
        }
    }

    private var coreTabView: some View {
        TabView {
            HomeView(appState: appState)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            LibraryView(appState: appState)
                .tabItem {
                    Label("Library", systemImage: "square.stack.fill")
                }

            SearchView(appState: appState)
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }

            SettingsView(appState: appState)
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
    }
}
