import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var playerManager: PlayerManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.modelContext) private var modelContext

    @StateObject private var libraryVM = LibraryViewModel()
    @StateObject private var searchVM = SearchViewModel()
    @StateObject private var playerVM = PlayerViewModel()

    @State private var selectedSection: SidebarSection? = .songs
    @State private var selectedPlaylist: Playlist?
    @State private var selectedTag: Tag?
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        Group {
            if authManager.isAuthenticated {
                mainContent
            } else {
                LoginView()
            }
        }
    }

    private var mainContent: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                selectedSection: $selectedSection,
                selectedPlaylist: $selectedPlaylist,
                selectedTag: $selectedTag
            )
            .environmentObject(libraryVM)
            .environmentObject(playerManager)
            .frame(minWidth: 200)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                SearchField(text: $searchVM.searchText)
                    .frame(width: 200)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                // Sync progress banner
                if libraryVM.isSyncing {
                    SyncProgressBanner(libraryVM: libraryVM)
                }

                // Mini player
                if playerManager.currentSong != nil {
                    MiniPlayerView()
                        .environmentObject(playerVM)
                        .environmentObject(playerManager)
                }
            }
        }
        .sheet(isPresented: $playerVM.showFullPlayer) {
            NowPlayingView()
                .environmentObject(playerVM)
                .environmentObject(playerManager)
        }
        .task {
            // Set up background sync actor with model container
            libraryVM.setModelContainer(modelContext.container)

            // Load cached data immediately
            await libraryVM.loadAll()

            // Check if sync is needed in background
            if await libraryVM.checkSyncNeeded() {
                await libraryVM.sync()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshLibrary)) { _ in
            Task {
                // Force sync on manual refresh
                await libraryVM.sync()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showErrorLog)) { _ in
            openWindow(id: "error-log")
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if !searchVM.searchText.isEmpty {
            SearchView()
                .environmentObject(searchVM)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
                .environmentObject(playerManager)
        } else if let playlist = selectedPlaylist {
            PlaylistDetailView(
                playlist: playlist,
                initialSongs: libraryVM.getPlaylistSongs(for: playlist)
            )
            .id(playlist.id)
            .environmentObject(libraryVM)
            .environmentObject(playerVM)
            .environmentObject(playerManager)
        } else if let tag = selectedTag {
            TagDetailView(tag: tag)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
                .environmentObject(playerManager)
        } else {
            switch selectedSection {
            case .songs:
                SongsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
                    .environmentObject(playerManager)
                    .environmentObject(authManager)
            case .albums:
                AlbumsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
                    .environmentObject(playerManager)
            case .artists:
                ArtistsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
                    .environmentObject(playerManager)
            case .favorites:
                FavoritesView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
                    .environmentObject(playerManager)
            case .downloads:
                DownloadsView()
                    .environmentObject(playerVM)
                    .environmentObject(playerManager)
            case .upload:
                UploadView()
            case .none:
                Text("Select an item from the sidebar")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SearchField: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)

            TextField("Search", text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)

            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(Color(.textBackgroundColor))
        .cornerRadius(8)
        .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
            isFocused = true
        }
    }
}

// MARK: - Sync Progress Banner

struct SyncProgressBanner: View {
    @ObservedObject var libraryVM: LibraryViewModel

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .scaleEffect(0.7)

            if let progress = libraryVM.syncProgress {
                Text(progress.description)
                    .font(.caption)
            } else {
                Text("Syncing library...")
                    .font(.caption)
            }

            Spacer()

            Button("Cancel") {
                libraryVM.cancelSync()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
            .font(.caption)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case favorites = "Favorites"
    case downloads = "Downloads"
    case upload = "Upload"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .songs: return "music.note"
        case .albums: return "square.stack"
        case .artists: return "person.2"
        case .favorites: return "heart.fill"
        case .downloads: return "arrow.down.circle"
        case .upload: return "arrow.up.circle"
        }
    }

    // Exclude downloads and upload from the library list (handled separately)
    static var librarySections: [SidebarSection] {
        [.songs, .albums, .artists, .favorites]
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthManager.shared)
        .environmentObject(PlayerManager.shared)
}
