import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var playerManager: PlayerManager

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
            if playerManager.currentSong != nil {
                MiniPlayerView()
                    .environmentObject(playerVM)
            }
        }
        .sheet(isPresented: $playerVM.showFullPlayer) {
            NowPlayingView()
                .environmentObject(playerVM)
        }
        .task {
            await libraryVM.loadAll()
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshLibrary)) { _ in
            Task {
                await libraryVM.loadAll()
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if !searchVM.searchText.isEmpty {
            SearchView()
                .environmentObject(searchVM)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
        } else if let playlist = selectedPlaylist {
            PlaylistDetailView(playlist: playlist)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
        } else if let tag = selectedTag {
            TagDetailView(tag: tag)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
        } else {
            switch selectedSection {
            case .songs:
                SongsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
            case .albums:
                AlbumsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
            case .artists:
                ArtistsView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
            case .favorites:
                FavoritesView()
                    .environmentObject(libraryVM)
                    .environmentObject(playerVM)
            case .none:
                Text("Select an item from the sidebar")
                    .foregroundColor(.secondary)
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

enum SidebarSection: String, CaseIterable, Identifiable {
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case favorites = "Favorites"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .songs: return "music.note"
        case .albums: return "square.stack"
        case .artists: return "person.2"
        case .favorites: return "heart.fill"
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthManager.shared)
        .environmentObject(PlayerManager.shared)
}
