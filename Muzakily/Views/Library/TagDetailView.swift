import SwiftUI

struct TagDetailView: View {
    let tag: Tag
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var songs: [Song] = []
    @State private var isLoading = true
    @State private var selectedSongs: Set<Song.ID> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Label(tag.name, systemImage: "tag.fill")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                if isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                }

                Button("Play All") {
                    Task {
                        await playerVM.play(songs: songs)
                    }
                }
                .disabled(songs.isEmpty)
            }
            .padding()

            Divider()

            if songs.isEmpty && !isLoading {
                emptyState
            } else {
                songTable
            }
        }
        .background(Color(.windowBackgroundColor))
        .task {
            await loadTagSongs()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "tag")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No songs with this tag")
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var songTable: some View {
        Table(songs, selection: $selectedSongs) {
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
                SongContextMenu(songs: selectedSongsList)
                    .environmentObject(playerVM)
                    .environmentObject(libraryVM)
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

    private func loadTagSongs() async {
        isLoading = true

        do {
            let queryItems = [URLQueryItem(name: "tag_id", value: String(tag.id))]
            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.songs,
                queryItems: queryItems
            )
            songs = response.data
        } catch {
            libraryVM.error = "Failed to load tag songs: \(error.localizedDescription)"
        }

        isLoading = false
    }
}

#Preview {
    TagDetailView(tag: Tag(
        id: 1,
        name: "Chill",
        color: "#3B82F6",
        songCount: 42,
        createdAt: nil,
        updatedAt: nil
    ))
    .environmentObject(LibraryViewModel())
    .environmentObject(PlayerViewModel())
}
