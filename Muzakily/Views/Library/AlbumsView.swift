import SwiftUI

struct AlbumsView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var selectedAlbum: Album?

    private let columns = [
        GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 20)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Albums")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                if libraryVM.isLoadingAlbums {
                    ProgressView()
                        .scaleEffect(0.7)
                }
            }
            .padding()

            Divider()

            if libraryVM.albums.isEmpty && !libraryVM.isLoadingAlbums {
                emptyState
            } else {
                albumGrid
            }
        }
        .background(Color(.windowBackgroundColor))
        .sheet(item: $selectedAlbum) { album in
            AlbumDetailView(album: album)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.stack")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No albums found")
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var albumGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(libraryVM.albums) { album in
                    AlbumCard(album: album)
                        .onTapGesture {
                            selectedAlbum = album
                        }
                        .contextMenu {
                            Button("Play") {
                                playAlbum(album)
                            }
                            Button("Play Next") {
                                // Would need to fetch album songs
                            }
                            Button("Add to Queue") {
                                // Would need to fetch album songs
                            }
                        }
                }
            }
            .padding()
        }
        .onAppear {
            if libraryVM.albums.isEmpty {
                Task {
                    await libraryVM.loadAlbums()
                }
            }
        }
    }

    private func playAlbum(_ album: Album) {
        Task {
            if let fullAlbum = await libraryVM.getAlbum(album.id),
               let songs = fullAlbum.songs {
                await playerVM.play(songs: songs)
            }
        }
    }
}

struct AlbumCard: View {
    let album: Album

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Album art
            AlbumArtView(album: album)
                .frame(width: 160, height: 160)
                .cornerRadius(8)
                .shadow(color: .black.opacity(0.2), radius: 4, y: 2)

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(album.displayArtist)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                if let year = album.year {
                    Text(String(year))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(width: 160)
    }
}

struct AlbumArtView: View {
    let album: Album

    var body: some View {
        AsyncImage(url: album.coverURL) { phase in
            switch phase {
            case .empty:
                placeholderView
            case .success(let image):
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            case .failure:
                placeholderView
            @unknown default:
                placeholderView
            }
        }
    }

    private var placeholderView: some View {
        ZStack {
            Color(.controlBackgroundColor)
            Image(systemName: "music.note")
                .font(.largeTitle)
                .foregroundColor(.secondary)
        }
    }
}

struct AlbumDetailView: View {
    let album: Album
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var fullAlbum: Album?
    @State private var isLoading = true

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Close") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Text(album.title)
                    .font(.headline)

                Spacer()

                Button("Play All") {
                    if let songs = fullAlbum?.songs {
                        Task {
                            await playerVM.play(songs: songs)
                        }
                    }
                }
                .disabled(fullAlbum?.songs?.isEmpty ?? true)
            }
            .padding()

            Divider()

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let songs = fullAlbum?.songs {
                List(songs) { song in
                    HStack {
                        if let track = song.trackNumber {
                            Text("\(track)")
                                .foregroundColor(.secondary)
                                .frame(width: 30)
                        }

                        Text(song.title)

                        Spacer()

                        Text(song.formattedDuration)
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let index = songs.firstIndex(of: song) {
                            Task {
                                await playerVM.play(songs: songs, startingAt: index)
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 500, height: 400)
        .task {
            fullAlbum = await libraryVM.getAlbum(album.id)
            isLoading = false
        }
    }
}

#Preview {
    AlbumsView()
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
}
