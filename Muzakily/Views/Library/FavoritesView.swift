import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var selectedSongs: Set<Song.ID> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Favorites")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                Button("Play All") {
                    Task {
                        await playerVM.play(songs: libraryVM.favorites)
                    }
                }
                .disabled(libraryVM.favorites.isEmpty)
            }
            .padding()

            Divider()

            if libraryVM.isLoadingSongs {
                ProgressView("Loading...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if libraryVM.favorites.isEmpty {
                emptyState
            } else {
                favoritesList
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
            Image(systemName: "heart")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("No favorites yet")
                .font(.title2)
                .foregroundColor(.secondary)

            Text("Songs you mark as favorites will appear here")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var favoritesList: some View {
        Table(libraryVM.favorites, selection: $selectedSongs) {
            TableColumn("Title") { song in
                Text(song.title)
            }
            .width(min: 200)

            TableColumn("Artist", value: \.displayArtist)
                .width(min: 120)

            TableColumn("Album", value: \.displayAlbum)
                .width(min: 120)

            TableColumn("Favorite") { song in
                // Always true in favorites list, but kept for visual consistency
                Image(systemName: "heart.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
                    .accessibilityLabel("Favorite")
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
                let selectedSongsList = libraryVM.favorites.filter { ids.contains($0.id) }

                Button("Play") {
                    if let first = selectedSongsList.first,
                       let index = libraryVM.favorites.firstIndex(of: first) {
                        Task {
                            await playerVM.play(songs: libraryVM.favorites, startingAt: index)
                        }
                    }
                }

                Button("Remove from Favorites") {
                    Task {
                        for song in selectedSongsList {
                            await libraryVM.toggleFavorite(song)
                        }
                    }
                }
            }
        } primaryAction: { ids in
            if let firstId = ids.first,
               let index = libraryVM.favorites.firstIndex(where: { $0.id == firstId }) {
                Task {
                    await playerVM.play(songs: libraryVM.favorites, startingAt: index)
                }
            }
        }
    }
}

#Preview {
    FavoritesView()
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
}
