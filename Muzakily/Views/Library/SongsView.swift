import SwiftUI

struct SongsView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var selectedSongs: Set<Song.ID> = []
    @State private var sortOrder = [KeyPathComparator(\Song.title)]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Songs")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                if libraryVM.isLoadingSongs {
                    ProgressView()
                        .scaleEffect(0.7)
                }

                Menu {
                    ForEach(SongSortField.allCases, id: \.self) { field in
                        Button {
                            libraryVM.sortSongs(by: field)
                        } label: {
                            HStack {
                                Text(field.displayName)
                                if libraryVM.songSortField == field {
                                    Image(systemName: libraryVM.songSortAscending ? "chevron.up" : "chevron.down")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .frame(width: 80)
            }
            .padding()

            Divider()

            // Song list
            if libraryVM.songs.isEmpty && !libraryVM.isLoadingSongs {
                emptyState
            } else {
                songTable
            }
        }
        .background(Color(.windowBackgroundColor))
        .task {
            if libraryVM.songs.isEmpty {
                await libraryVM.loadSongs()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No songs found")
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var songTable: some View {
        Table(libraryVM.songs, selection: $selectedSongs) {
            TableColumn("Title") { song in
                SongTitleCell(song: song)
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

            TableColumn("Plays") { song in
                Text("\(song.playCount)")
                    .monospacedDigit()
            }
            .width(50)
        }
        .contextMenu(forSelectionType: Song.ID.self) { ids in
            if !ids.isEmpty {
                let selectedSongsList = libraryVM.songs.filter { ids.contains($0.id) }
                SongContextMenu(songs: selectedSongsList)
                    .environmentObject(playerVM)
                    .environmentObject(libraryVM)
            }
        } primaryAction: { ids in
            if let firstId = ids.first,
               let index = libraryVM.songs.firstIndex(where: { $0.id == firstId }) {
                Task {
                    await playerVM.play(songs: libraryVM.songs, startingAt: index)
                }
            }
        }
    }
}

struct SongTitleCell: View {
    let song: Song
    @EnvironmentObject var playerManager: PlayerManager

    var isPlaying: Bool {
        playerManager.currentSong?.id == song.id
    }

    var body: some View {
        HStack(spacing: 8) {
            if isPlaying {
                Image(systemName: playerManager.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                    .foregroundColor(.accentColor)
                    .font(.caption)
            }

            Text(song.title)
                .lineLimit(1)

            if song.isFavorite {
                Image(systemName: "heart.fill")
                    .foregroundColor(.red)
                    .font(.caption)
            }
        }
    }
}

struct SongContextMenu: View {
    let songs: [Song]
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var libraryVM: LibraryViewModel

    var body: some View {
        Button("Play") {
            if let first = songs.first,
               let index = libraryVM.songs.firstIndex(of: first) {
                Task {
                    await playerVM.play(songs: libraryVM.songs, startingAt: index)
                }
            }
        }

        Button("Play Next") {
            songs.forEach { playerVM.playNextInQueue($0) }
        }

        Button("Add to Queue") {
            songs.forEach { playerVM.addToQueue($0) }
        }

        Divider()

        if songs.count == 1, let song = songs.first {
            Button(song.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                Task {
                    await libraryVM.toggleFavorite(song)
                }
            }
        }

        Divider()

        Menu("Add to Playlist") {
            ForEach(libraryVM.playlists.filter { !$0.isSmart }) { playlist in
                Button(playlist.name) {
                    Task {
                        await libraryVM.addSongsToPlaylist(
                            playlist.id,
                            songIds: songs.map { $0.id }
                        )
                    }
                }
            }
        }
    }
}

#Preview {
    SongsView()
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
        .environmentObject(PlayerManager.shared)
}
