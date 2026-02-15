import SwiftUI

@main
struct MuzakilyApp: App {
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var playerManager = PlayerManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authManager)
                .environmentObject(playerManager)
                .frame(minWidth: 1000, minHeight: 600)
        }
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
    }
}
