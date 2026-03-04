import SwiftUI

struct PlaylistDetailView: View {
    let playlist: Playlist
    let initialSongs: [Song]
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var fullPlaylist: Playlist?
    @State private var songs: [Song]
    @State private var isLoading = false
    @State private var selectedSongs: Set<Song.ID> = []

    init(playlist: Playlist, initialSongs: [Song]) {
        self.playlist = playlist
        self.initialSongs = initialSongs
        _songs = State(initialValue: initialSongs)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: 20) {
                // Playlist cover
                playlistCover
                    .frame(width: 150, height: 150)
                    .cornerRadius(8)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)

                // Info
                VStack(alignment: .leading, spacing: 8) {
                    if playlist.isSmart {
                        Label("Smart Playlist", systemImage: "gearshape")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Text(playlist.name)
                        .font(.title)
                        .fontWeight(.bold)

                    if let description = playlist.description {
                        Text(description)
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 16) {
                        // For smart playlists, use actual song count from local evaluation
                        let songCount = playlist.isSmart ? songs.count : (fullPlaylist?.songCount ?? playlist.songCount ?? 0)
                        Text("\(songCount) songs")
                            .foregroundColor(.secondary)

                        // For smart playlists, calculate duration from actual matched songs
                        let duration: String = {
                            if playlist.isSmart {
                                let totalSeconds = songs.reduce(0.0) { $0 + $1.length }
                                return Playlist.formatDuration(totalSeconds)
                            }
                            return fullPlaylist?.formattedDuration ?? playlist.formattedDuration
                        }()
                        if !duration.isEmpty {
                            Text(duration)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            Task {
                                await playerVM.play(songs: songs)
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(songs.isEmpty)

                        Button {
                            Task {
                                await playerVM.play(songs: songs.shuffled())
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                        }
                        .disabled(songs.isEmpty)
                    }
                }

                Spacer()
            }
            .padding()

            Divider()

            // Songs
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !songs.isEmpty {
                songTable(songs: songs)
            } else {
                emptyState
            }
        }
        .background(Color(.windowBackgroundColor))
        .task {
            // For regular playlists, refresh from API in background
            // Smart playlists use local evaluation, so no API call needed
            if !playlist.isSmart {
                let refreshed = await libraryVM.refreshPlaylistSongs(playlist.id)
                if refreshed != songs {
                    songs = refreshed
                }
            }

            // Fetch full playlist metadata
            fullPlaylist = await libraryVM.getPlaylist(playlist.id)
        }
        .onChange(of: libraryVM.songs) { _, _ in
            // Update playlist songs when library syncs
            let updated = libraryVM.getPlaylistSongs(for: playlist)
            if updated != songs {
                songs = updated
            }
        }
    }

    private var playlistCover: some View {
        AsyncImage(url: playlist.coverURL) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            default:
                ZStack {
                    LinearGradient(
                        colors: [Color.blue.opacity(0.6), Color.purple.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: playlist.isSmart ? "bolt.fill" : "music.note.list")
                        .font(.largeTitle)
                        .foregroundColor(.white)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("No songs in this playlist")
                .font(.title2)
                .foregroundColor(.secondary)

            if !playlist.isSmart {
                Text("Add songs from your library")
                    .font(.body)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func songTable(songs: [Song]) -> some View {
        Table(songs, selection: $selectedSongs) {
            TableColumn("#") { song in
                if let index = songs.firstIndex(of: song) {
                    Text("\(index + 1)")
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
            .width(40)

            TableColumn("Title") { song in
                Text(song.title)
            }
            .width(min: 200)

            TableColumn("Artist", value: \.displayArtist)
                .width(min: 120)

            TableColumn("Album", value: \.displayAlbum)
                .width(min: 120)

            TableColumn("") { song in
                if song.isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
            .width(24)

            TableColumn("Duration") { song in
                Text(song.formattedDuration)
                    .monospacedDigit()
            }
            .width(60)
        }
        .contextMenu(forSelectionType: Song.ID.self) { ids in
            if !ids.isEmpty {
                let selectedSongsList = songs.filter { ids.contains($0.id) }

                Button("Play") {
                    if let first = selectedSongsList.first,
                       let index = songs.firstIndex(of: first) {
                        Task {
                            await playerVM.play(songs: songs, startingAt: index)
                        }
                    }
                }

                if !playlist.isSmart {
                    Divider()

                    Button("Remove from Playlist", role: .destructive) {
                        Task {
                            let idsToRemove = selectedSongsList.map { $0.id }
                            await libraryVM.removeSongsFromPlaylist(playlist.id, songIds: idsToRemove)
                            self.songs = await libraryVM.refreshPlaylistSongs(playlist.id)
                            self.fullPlaylist = await libraryVM.getPlaylist(playlist.id)
                        }
                    }
                }
            }
        } primaryAction: { ids in
            if let firstId = ids.first,
               let index = songs.firstIndex(where: { $0.id == firstId }) {
                Task {
                    await playerVM.play(songs: songs, startingAt: index)
                }
            }
        }
    }
}

#Preview {
    PlaylistDetailView(
        playlist: Playlist(
            id: "1",
            name: "My Playlist",
            slug: "my-playlist",
            description: "A great playlist",
            cover: nil,
            isSmart: false,
            rules: nil,
            songCount: 10,
            totalLength: 3600,
            createdAt: nil,
            updatedAt: nil
        ),
        initialSongs: []
    )
    .environmentObject(LibraryViewModel())
    .environmentObject(PlayerViewModel())
}
