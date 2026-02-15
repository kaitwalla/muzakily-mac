import Foundation
import SwiftUI
import Combine

@MainActor
class LibraryViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published var songs: [Song] = []
    @Published var albums: [Album] = []
    @Published var artists: [Artist] = []
    @Published var playlists: [Playlist] = []
    @Published var tags: [Tag] = []
    @Published var favorites: [Song] = []

    @Published var isLoadingSongs = false
    @Published var isLoadingAlbums = false
    @Published var isLoadingArtists = false
    @Published var isLoadingPlaylists = false
    @Published var isLoadingTags = false

    @Published var songSearchText = ""
    @Published var songSortField: SongSortField = .title
    @Published var songSortAscending = true

    @Published var error: String?

    // MARK: - Pagination

    private var songsPage = 1
    private var songsHasMore = true
    private var albumsPage = 1
    private var albumsHasMore = true
    private var artistsPage = 1
    private var artistsHasMore = true

    private let pageSize = 50

    // MARK: - Initialization

    init() {
        setupSearch()
    }

    private var searchCancellable: AnyCancellable?

    private func setupSearch() {
        searchCancellable = $songSearchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] _ in
                Task {
                    await self?.refreshSongs()
                }
            }
    }

    // MARK: - Load All

    func loadAll() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadSongs() }
            group.addTask { await self.loadAlbums() }
            group.addTask { await self.loadArtists() }
            group.addTask { await self.loadPlaylists() }
            group.addTask { await self.loadTags() }
        }
    }

    // MARK: - Songs

    func loadSongs() async {
        guard !isLoadingSongs else { return }
        isLoadingSongs = true

        do {
            var queryItems = [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "sort", value: songSortField.rawValue),
                URLQueryItem(name: "direction", value: songSortAscending ? "asc" : "desc")
            ]

            if !songSearchText.isEmpty {
                queryItems.append(URLQueryItem(name: "search", value: songSearchText))
            }

            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.songs,
                queryItems: queryItems
            )

            songs = response.data
            songsPage = 1
            songsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load songs: \(error.localizedDescription)"
        }

        isLoadingSongs = false
    }

    func loadMoreSongs() async {
        guard !isLoadingSongs, songsHasMore else { return }
        isLoadingSongs = true

        do {
            let nextPage = songsPage + 1
            var queryItems = [
                URLQueryItem(name: "page", value: String(nextPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "sort", value: songSortField.rawValue),
                URLQueryItem(name: "direction", value: songSortAscending ? "asc" : "desc")
            ]

            if !songSearchText.isEmpty {
                queryItems.append(URLQueryItem(name: "search", value: songSearchText))
            }

            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.songs,
                queryItems: queryItems
            )

            songs.append(contentsOf: response.data)
            songsPage = nextPage
            songsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load more songs: \(error.localizedDescription)"
        }

        isLoadingSongs = false
    }

    func refreshSongs() async {
        songsPage = 1
        songsHasMore = true
        await loadSongs()
    }

    func sortSongs(by field: SongSortField) {
        if songSortField == field {
            songSortAscending.toggle()
        } else {
            songSortField = field
            songSortAscending = true
        }
        Task {
            await refreshSongs()
        }
    }

    // MARK: - Albums

    func loadAlbums() async {
        guard !isLoadingAlbums else { return }
        isLoadingAlbums = true

        do {
            let queryItems = [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: AlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.albums,
                queryItems: queryItems
            )

            albums = response.data
            albumsPage = 1
            albumsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load albums: \(error.localizedDescription)"
        }

        isLoadingAlbums = false
    }

    func loadMoreAlbums() async {
        guard !isLoadingAlbums, albumsHasMore else { return }
        isLoadingAlbums = true

        do {
            let nextPage = albumsPage + 1
            let queryItems = [
                URLQueryItem(name: "page", value: String(nextPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: AlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.albums,
                queryItems: queryItems
            )

            albums.append(contentsOf: response.data)
            albumsPage = nextPage
            albumsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load more albums: \(error.localizedDescription)"
        }

        isLoadingAlbums = false
    }

    func getAlbum(_ id: Int) async -> Album? {
        do {
            let response: SingleAlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.album(id)
            )
            return response.data
        } catch {
            self.error = "Failed to load album: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - Artists

    func loadArtists() async {
        guard !isLoadingArtists else { return }
        isLoadingArtists = true

        do {
            let queryItems = [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: ArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artists,
                queryItems: queryItems
            )

            artists = response.data
            artistsPage = 1
            artistsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load artists: \(error.localizedDescription)"
        }

        isLoadingArtists = false
    }

    func loadMoreArtists() async {
        guard !isLoadingArtists, artistsHasMore else { return }
        isLoadingArtists = true

        do {
            let nextPage = artistsPage + 1
            let queryItems = [
                URLQueryItem(name: "page", value: String(nextPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: ArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artists,
                queryItems: queryItems
            )

            artists.append(contentsOf: response.data)
            artistsPage = nextPage
            artistsHasMore = response.meta?.currentPage ?? 1 < response.meta?.lastPage ?? 1
        } catch {
            self.error = "Failed to load more artists: \(error.localizedDescription)"
        }

        isLoadingArtists = false
    }

    func getArtist(_ id: Int) async -> Artist? {
        do {
            let response: SingleArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artist(id)
            )
            return response.data
        } catch {
            self.error = "Failed to load artist: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - Playlists

    func loadPlaylists() async {
        guard !isLoadingPlaylists else { return }
        isLoadingPlaylists = true

        do {
            let response: PlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlists
            )
            playlists = response.data
        } catch {
            self.error = "Failed to load playlists: \(error.localizedDescription)"
        }

        isLoadingPlaylists = false
    }

    func getPlaylist(_ id: Int) async -> Playlist? {
        do {
            let response: SinglePlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlist(id)
            )
            return response.data
        } catch {
            self.error = "Failed to load playlist: \(error.localizedDescription)"
            return nil
        }
    }

    func createPlaylist(name: String, description: String? = nil, isSmart: Bool = false, rules: SmartPlaylistRules? = nil) async -> Playlist? {
        do {
            let request = CreatePlaylistRequest(
                name: name,
                description: description,
                isSmart: isSmart,
                rules: rules
            )

            let response: SinglePlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlists,
                method: .post,
                body: request
            )

            await loadPlaylists()
            return response.data
        } catch {
            self.error = "Failed to create playlist: \(error.localizedDescription)"
            return nil
        }
    }

    func deletePlaylist(_ id: Int) async {
        do {
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.playlist(id),
                method: .delete
            )
            playlists.removeAll { $0.id == id }
        } catch {
            self.error = "Failed to delete playlist: \(error.localizedDescription)"
        }
    }

    func addSongsToPlaylist(_ playlistId: Int, songIds: [Int]) async {
        do {
            let request = AddSongsToPlaylistRequest(songIds: songIds)
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                method: .post,
                body: request
            )
            // Refresh the playlist to update local state
            if let index = playlists.firstIndex(where: { $0.id == playlistId }),
               let updated = await getPlaylist(playlistId) {
                playlists[index] = updated
            }
        } catch {
            self.error = "Failed to add songs: \(error.localizedDescription)"
        }
    }

    func removeSongFromPlaylist(_ playlistId: Int, songId: Int) async {
        do {
            try await APIClient.shared.requestVoid(
                endpoint: "\(APIConfig.Endpoints.playlistSongs(playlistId))/\(songId)",
                method: .delete
            )
            // Refresh the playlist to update local state
            if let index = playlists.firstIndex(where: { $0.id == playlistId }),
               let updated = await getPlaylist(playlistId) {
                playlists[index] = updated
            }
        } catch {
            self.error = "Failed to remove song: \(error.localizedDescription)"
        }
    }

    // MARK: - Tags

    func loadTags() async {
        guard !isLoadingTags else { return }
        isLoadingTags = true

        do {
            let response: TagResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.tags
            )
            tags = response.data
        } catch {
            self.error = "Failed to load tags: \(error.localizedDescription)"
        }

        isLoadingTags = false
    }

    // MARK: - Favorites

    func loadFavorites() async {
        do {
            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.favorites
            )
            favorites = response.data
        } catch {
            self.error = "Failed to load favorites: \(error.localizedDescription)"
        }
    }

    func toggleFavorite(_ song: Song) async {
        do {
            if song.isFavorite {
                try await APIClient.shared.requestVoid(
                    endpoint: "\(APIConfig.Endpoints.favorites)/\(song.id)",
                    method: .delete
                )
            } else {
                let request = FavoriteRequest(songId: song.id)
                try await APIClient.shared.requestVoid(
                    endpoint: APIConfig.Endpoints.favorites,
                    method: .post,
                    body: request
                )
            }

            // Update local state
            if let index = songs.firstIndex(where: { $0.id == song.id }) {
                // Refresh the song
                await refreshSong(at: index)
            }

            await loadFavorites()
        } catch {
            self.error = "Failed to update favorite: \(error.localizedDescription)"
        }
    }

    private func refreshSong(at index: Int) async {
        let songId = songs[index].id
        do {
            let response: SingleSongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.song(songId)
            )
            // Re-find the index after await since array may have changed
            if let currentIndex = songs.firstIndex(where: { $0.id == songId }) {
                songs[currentIndex] = response.data
            }
        } catch {
            // Ignore refresh errors
        }
    }
}

enum SongSortField: String, CaseIterable {
    case title = "title"
    case artist = "artist"
    case album = "album"
    case duration = "duration"
    case year = "year"
    case playCount = "play_count"
    case createdAt = "created_at"

    var displayName: String {
        switch self {
        case .title: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .duration: return "Duration"
        case .year: return "Year"
        case .playCount: return "Play Count"
        case .createdAt: return "Date Added"
        }
    }
}
