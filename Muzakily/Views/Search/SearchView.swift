import SwiftUI

struct SearchView: View {
    @EnvironmentObject var searchVM: SearchViewModel
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Search Results")
                    .font(.title)
                    .fontWeight(.bold)

                if !searchVM.searchText.isEmpty {
                    Text("for \"\(searchVM.searchText)\"")
                        .foregroundColor(.secondary)
                }

                Spacer()

                if searchVM.isSearching {
                    ProgressView()
                        .scaleEffect(0.7)
                }
            }
            .padding()

            // Tabs
            Picker("Category", selection: $searchVM.selectedTab) {
                ForEach(SearchTab.allCases, id: \.self) { tab in
                    Label(tab.rawValue, systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            Divider()
                .padding(.top)

            // Results
            if searchVM.searchText.isEmpty {
                emptySearchState
            } else if !searchVM.hasResults && !searchVM.isSearching {
                noResultsState
            } else {
                searchResults
            }
        }
        .background(Color(.windowBackgroundColor))
    }

    private var emptySearchState: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("Search your library")
                .font(.title2)
                .foregroundColor(.secondary)

            Text("Find songs, albums, artists, and playlists")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noResultsState: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("No results found")
                .font(.title2)
                .foregroundColor(.secondary)

            Text("Try a different search term")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var searchResults: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                switch searchVM.selectedTab {
                case .all:
                    if !searchVM.songs.isEmpty {
                        resultsSection(title: "Songs", count: searchVM.songs.count) {
                            ForEach(searchVM.songs.prefix(5)) { song in
                                SongSearchRow(song: song)
                                    .environmentObject(playerVM)
                            }

                            if searchVM.songs.count > 5 {
                                Button("Show all \(searchVM.songs.count) songs") {
                                    searchVM.selectedTab = .songs
                                }
                                .foregroundColor(.accentColor)
                            }
                        }
                    }

                    if !searchVM.albums.isEmpty {
                        resultsSection(title: "Albums", count: searchVM.albums.count) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 160), spacing: 16)], spacing: 16) {
                                ForEach(searchVM.albums.prefix(6)) { album in
                                    AlbumCard(album: album)
                                }
                            }

                            if searchVM.albums.count > 6 {
                                Button("Show all \(searchVM.albums.count) albums") {
                                    searchVM.selectedTab = .albums
                                }
                                .foregroundColor(.accentColor)
                            }
                        }
                    }

                    if !searchVM.artists.isEmpty {
                        resultsSection(title: "Artists", count: searchVM.artists.count) {
                            ForEach(searchVM.artists.prefix(5)) { artist in
                                ArtistRow(artist: artist)
                            }

                            if searchVM.artists.count > 5 {
                                Button("Show all \(searchVM.artists.count) artists") {
                                    searchVM.selectedTab = .artists
                                }
                                .foregroundColor(.accentColor)
                            }
                        }
                    }

                    if !searchVM.playlists.isEmpty {
                        resultsSection(title: "Playlists", count: searchVM.playlists.count) {
                            ForEach(searchVM.playlists.prefix(5)) { playlist in
                                PlaylistSearchRow(playlist: playlist)
                            }

                            if searchVM.playlists.count > 5 {
                                Button("Show all \(searchVM.playlists.count) playlists") {
                                    searchVM.selectedTab = .playlists
                                }
                                .foregroundColor(.accentColor)
                            }
                        }
                    }

                case .songs:
                    ForEach(searchVM.songs) { song in
                        SongSearchRow(song: song)
                            .environmentObject(playerVM)
                    }

                case .albums:
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 180), spacing: 20)], spacing: 20) {
                        ForEach(searchVM.albums) { album in
                            AlbumCard(album: album)
                        }
                    }

                case .artists:
                    ForEach(searchVM.artists) { artist in
                        ArtistRow(artist: artist)
                    }

                case .playlists:
                    ForEach(searchVM.playlists) { playlist in
                        PlaylistSearchRow(playlist: playlist)
                    }
                }
            }
            .padding()
        }
    }

    private func resultsSection<Content: View>(
        title: String,
        count: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.headline)

                Text("(\(count))")
                    .foregroundColor(.secondary)
            }

            content()
        }
    }
}

struct SongSearchRow: View {
    let song: Song
    @EnvironmentObject var playerVM: PlayerViewModel

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: song.albumCoverURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                default:
                    Color(.controlBackgroundColor)
                        .overlay {
                            Image(systemName: "music.note")
                                .foregroundColor(.secondary)
                        }
                }
            }
            .frame(width: 44, height: 44)
            .cornerRadius(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text("\(song.displayArtist) - \(song.displayAlbum)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if song.isFavorite {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
                    .accessibilityLabel("Favorite")
            }

            Text(song.formattedDuration)
                .font(.caption)
                .foregroundColor(.secondary)
                .monospacedDigit()

            Button {
                Task {
                    await playerVM.play(song: song)
                }
            } label: {
                Image(systemName: "play.fill")
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            Task {
                await playerVM.play(song: song)
            }
        }
    }
}

struct PlaylistSearchRow: View {
    let playlist: Playlist

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: playlist.coverURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                default:
                    ZStack {
                        LinearGradient(
                            colors: [Color.blue.opacity(0.5), Color.purple.opacity(0.5)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: playlist.isSmart ? "bolt.fill" : "music.note.list")
                            .foregroundColor(.white)
                    }
                }
            }
            .frame(width: 44, height: 44)
            .cornerRadius(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .fontWeight(.medium)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if playlist.isSmart {
                        Label("Smart Playlist", systemImage: "gearshape")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if let count = playlist.songCount {
                        Text("\(count) songs")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SearchView()
        .environmentObject(SearchViewModel())
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
}
