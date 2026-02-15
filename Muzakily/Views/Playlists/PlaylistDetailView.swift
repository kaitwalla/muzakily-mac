import SwiftUI

struct PlaylistDetailView: View {
    let playlist: Playlist
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var fullPlaylist: Playlist?
    @State private var isLoading = true
    @State private var selectedSongs: Set<Song.ID> = []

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
                        if let count = fullPlaylist?.songCount ?? playlist.songCount {
                            Text("\(count) songs")
                                .foregroundColor(.secondary)
                        }
                        if let duration = fullPlaylist?.formattedDuration ?? playlist.formattedDuration {
                            Text(duration)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            if let songs = fullPlaylist?.songs {
                                Task {
                                    await playerVM.play(songs: songs)
                                }
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(fullPlaylist?.songs?.isEmpty ?? true)

                        Button {
                            if let songs = fullPlaylist?.songs?.shuffled() {
                                Task {
                                    await playerVM.play(songs: songs)
                                }
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                        }
                        .disabled(fullPlaylist?.songs?.isEmpty ?? true)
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
            } else if let songs = fullPlaylist?.songs, !songs.isEmpty {
                songTable(songs: songs)
            } else {
                emptyState
            }
        }
        .background(Color(.windowBackgroundColor))
        .task {
            fullPlaylist = await libraryVM.getPlaylist(playlist.id)
            isLoading = false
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
                    Image(systemName: playlist.isSmart ? "gearshape" : "music.note.list")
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
                            for song in selectedSongsList {
                                await libraryVM.removeSongFromPlaylist(playlist.id, songId: song.id)
                            }
                            fullPlaylist = await libraryVM.getPlaylist(playlist.id)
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
    PlaylistDetailView(playlist: Playlist(
        id: 1,
        name: "My Playlist",
        description: "A great playlist",
        coverPath: nil,
        isSmart: false,
        rules: nil,
        songCount: 10,
        totalDuration: 3600,
        createdAt: nil,
        updatedAt: nil,
        songs: nil
    ))
    .environmentObject(LibraryViewModel())
    .environmentObject(PlayerViewModel())
}
