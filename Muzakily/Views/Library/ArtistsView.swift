import SwiftUI

struct ArtistsView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var selectedArtist: Artist?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Artists")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                if libraryVM.isLoadingArtists {
                    ProgressView()
                        .scaleEffect(0.7)
                }
            }
            .padding()

            Divider()

            if libraryVM.artists.isEmpty && !libraryVM.isLoadingArtists {
                emptyState
            } else {
                artistList
            }
        }
        .background(Color(.windowBackgroundColor))
        .sheet(item: $selectedArtist) { artist in
            ArtistDetailView(artist: artist)
                .environmentObject(libraryVM)
                .environmentObject(playerVM)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No artists found")
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var artistList: some View {
        List(libraryVM.artists) { artist in
            ArtistRow(artist: artist)
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedArtist = artist
                }
                .contextMenu {
                    Button("View Artist") {
                        selectedArtist = artist
                    }
                }
        }
        .listStyle(.inset)
        .onAppear {
            if libraryVM.artists.isEmpty {
                Task {
                    await libraryVM.loadArtists()
                }
            }
        }
    }
}

struct ArtistRow: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
            // Artist image
            AsyncImage(url: artist.imageURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                default:
                    Circle()
                        .fill(Color(.controlBackgroundColor))
                        .overlay {
                            Image(systemName: "person.fill")
                                .foregroundColor(.secondary)
                        }
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(Circle())

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(artist.name)
                    .fontWeight(.medium)

                HStack(spacing: 8) {
                    if let albumCount = artist.albumCount {
                        Text("\(albumCount) albums")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if let songCount = artist.songCount {
                        Text("\(songCount) songs")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundColor(.secondary)
                .font(.caption)
        }
        .padding(.vertical, 4)
    }
}

struct ArtistDetailView: View {
    let artist: Artist
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel

    @State private var fullArtist: Artist?
    @State private var albums: [Album] = []
    @State private var songs: [Song] = []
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

                Text(artist.name)
                    .font(.headline)

                Spacer()

                Button("Play All") {
                    Task {
                        await playerVM.play(songs: songs)
                    }
                }
                .disabled(songs.isEmpty)
            }
            .padding()

            Divider()

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Bio
                        if let bio = fullArtist?.bio, !bio.isEmpty {
                            Text(bio)
                                .font(.body)
                                .foregroundColor(.secondary)
                                .padding(.horizontal)
                        }

                        // Albums
                        if !albums.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Albums")
                                    .font(.headline)
                                    .padding(.horizontal)

                                ForEach(albums) { album in
                                    HStack {
                                        AlbumArtView(album: album)
                                            .frame(width: 50, height: 50)
                                            .cornerRadius(4)

                                        VStack(alignment: .leading) {
                                            Text(album.name)
                                                .fontWeight(.medium)
                                            if let year = album.year {
                                                Text(String(year))
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                        }

                                        Spacer()
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }

                        // Songs
                        if !songs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Songs")
                                    .font(.headline)
                                    .padding(.horizontal)

                                ForEach(songs) { song in
                                    HStack {
                                        Text(song.title)

                                        if song.isFavorite {
                                            Image(systemName: "heart.fill")
                                                .foregroundColor(.red)
                                                .font(.caption)
                                        }

                                        Spacer()
                                        Text(song.formattedDuration)
                                            .foregroundColor(.secondary)
                                            .monospacedDigit()
                                    }
                                    .padding(.horizontal)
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
                    }
                    .padding(.vertical)
                }
            }
        }
        .frame(width: 500, height: 500)
        .task {
            // getArtist is async (may fetch from API), others are local
            fullArtist = await libraryVM.getArtist(artist.id)
            albums = libraryVM.getArtistAlbums(artist.id)
            songs = libraryVM.getArtistSongs(artist.id)
            isLoading = false
        }
    }
}

#Preview {
    ArtistsView()
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
}
