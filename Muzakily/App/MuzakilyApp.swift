import SwiftUI
import SwiftData

@main
struct MuzakilyApp: App {
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var playerManager = PlayerManager.shared

    let modelContainer: ModelContainer

    init() {
        do {
            // Use a specific store URL with version in name to avoid migration issues
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let storeDirectory = appSupport.appendingPathComponent("Muzakily", isDirectory: true)

            // Create directory if needed
            try? FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)

            // Use v4 in filename (streaming cache model is additive, no migration needed)
            let storeURL = storeDirectory.appendingPathComponent("muzakily_v4.store")

            let schema = Schema([
                // Existing models
                DownloadedSong.self,
                LocalSong.self,
                LocalLibraryFolder.self,
                SyncProfile.self,
                // Library cache models
                CachedSong.self,
                CachedAlbum.self,
                CachedArtist.self,
                CachedPlaylist.self,
                CachedPlaylistSong.self,
                CachedTag.self,
                CachedSongTag.self,
                // Streaming cache model
                CachedStreamingSong.self
            ])
            let modelConfiguration = ModelConfiguration(
                "MuzakilyStore",
                schema: schema,
                url: storeURL,
                allowsSave: true,
                cloudKitDatabase: .none
            )

            modelContainer = try ModelContainer(
                for: schema,
                configurations: [modelConfiguration]
            )
        } catch {
            fatalError("Could not initialize ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authManager)
                .environmentObject(playerManager)
                .frame(minWidth: 1000, minHeight: 600)
                .task {
                    // Set model context for managers
                    let context = modelContainer.mainContext
                    DownloadManager.shared.setModelContext(context)
                    LocalLibraryManager.shared.setModelContext(context)
                    DeviceSyncManager.shared.setModelContext(context)
                    LibraryStore.shared.setModelContext(context)
                    StreamingCache.shared.setModelContext(context)

                    // Register device for remote control
                    if authManager.isAuthenticated {
                        await RemoteControlManager.shared.register()
                    }
                }
                .onChange(of: authManager.isAuthenticated) { _, isAuthenticated in
                    // Register/unregister for remote control when auth state changes
                    Task {
                        if isAuthenticated {
                            await RemoteControlManager.shared.register()
                        } else {
                            await RemoteControlManager.shared.unregister()
                        }
                    }
                }
                .onContinueUserActivity("com.muzakily.nowplaying") { activity in
                    HandoffManager.shared.handleIncomingActivity(activity)
                }
        }
        .modelContainer(modelContainer)
        .windowStyle(.hiddenTitleBar)
        .commands {
            MuzakilyCommands()
        }

        MenuBarExtra("Muzakily", systemImage: "music.note") {
            MenuBarPlayerView()
                .environmentObject(authManager)
                .environmentObject(playerManager)
        }
        .menuBarExtraStyle(.window)

        Window("Error Log", id: "error-log") {
            ErrorLogView()
        }
        .defaultSize(width: 600, height: 400)
    }
}
