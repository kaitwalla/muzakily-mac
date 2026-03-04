import Foundation
import SwiftUI
import SwiftData
import Combine

@MainActor
class LibraryViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published var songs: [Song] = [] {
        didSet {
            // Invalidate smart playlist cache when songs change
            smartPlaylistCache.removeAll()
        }
    }

    // Cache for smart playlist song results (invalidated when songs change)
    private var smartPlaylistCache: [String: [Song]] = [:]
    @Published var albums: [Album] = []
    @Published var artists: [Artist] = []
    @Published var playlists: [Playlist] = []
    @Published var tags: [Tag] = []
    var favorites: [Song] {
        songs.filter { $0.isFavorite }
    }

    @Published var isLoadingSongs = false
    @Published var isLoadingAlbums = false
    @Published var isLoadingArtists = false
    @Published var isLoadingPlaylists = false
    @Published var isLoadingTags = false

    @Published var songSearchText = ""
    @Published var songSortField: SongSortField = .title
    @Published var songSortAscending = true

    @Published var error: String?

    @Published var isSyncing = false
    @Published var lastSyncAt: Date?

    // Sync task for cancellation
    private var syncTask: Task<Void, Never>?

    // Progressive sync progress
    @Published var syncProgress: SyncProgress?

    struct SyncProgress {
        var songsLoaded: Int = 0
        var songsTotal: Int?
        var albumsLoaded: Int = 0
        var albumsTotal: Int?
        var artistsLoaded: Int = 0
        var artistsTotal: Int?
        var playlistsLoaded: Int = 0
        var playlistsTotal: Int?
        var tagsLoaded: Int = 0
        var tagsTotal: Int?

        var description: String {
            var parts: [String] = []
            if let total = songsTotal, songsLoaded < total {
                parts.append("\(songsLoaded)/\(total) songs")
            }
            if let total = albumsTotal, albumsLoaded < total {
                parts.append("\(albumsLoaded)/\(total) albums")
            }
            if let total = artistsTotal, artistsLoaded < total {
                parts.append("\(artistsLoaded)/\(total) artists")
            }
            return parts.isEmpty ? "Syncing..." : parts.joined(separator: ", ")
        }
    }

    // MARK: - Local Store

    private let store = LibraryStore.shared

    // Background sync actor for non-blocking database operations
    private var backgroundSyncActor: BackgroundSyncActor?

    /// Set the model container for background sync operations
    func setModelContainer(_ container: ModelContainer) {
        backgroundSyncActor = BackgroundSyncActor(modelContainer: container)
    }

    // MARK: - Pagination

    private let pageSize = 100

    // MARK: - Initialization

    init() {
        setupSearch()
        setupPlayRecordedListener()
    }

    private var searchCancellable: AnyCancellable?
    private var playRecordedCancellable: AnyCancellable?

    private func setupSearch() {
        searchCancellable = $songSearchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] query in
                guard let self = self else { return }
                // Local search - no API call needed
                if query.isEmpty {
                    self.songs = self.store.getAllSongs(sortBy: self.songSortField, ascending: self.songSortAscending)
                } else {
                    self.songs = self.store.searchSongs(query: query, sortBy: self.songSortField, ascending: self.songSortAscending)
                }
            }
    }

    private func setupPlayRecordedListener() {
        playRecordedCancellable = NotificationCenter.default
            .publisher(for: .songPlayRecorded)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self = self,
                      let songId = notification.userInfo?["songId"] as? String else { return }

                // Update local store
                self.store.incrementPlayCount(songId: songId)

                // Update in-memory array
                if let index = self.songs.firstIndex(where: { $0.id == songId }) {
                    let song = self.songs[index]
                    self.songs[index] = song.withPlayCount(song.playCount + 1)
                }
            }
    }

    // MARK: - Load All (Local-First)

    /// Loads all data from local store. If empty, triggers a sync.
    func loadAll() async {
        print("[LibraryVM] loadAll() called")

        // Load from local store immediately
        reloadFromStore()
        print("[LibraryVM] After reloadFromStore: \(songs.count) songs, \(albums.count) albums, \(artists.count) artists")

        // If we have no data at all, trigger initial sync
        if songs.isEmpty && albums.isEmpty && artists.isEmpty {
            print("[LibraryVM] No local data, triggering sync...")
            await sync()
        }
    }

    /// Reload all data from local store
    private func reloadFromStore() {
        songs = store.getAllSongs(sortBy: songSortField, ascending: songSortAscending)
        albums = store.getAllAlbums()
        artists = store.getAllArtists()
        playlists = store.getAllPlaylists()
        tags = store.getAllTags()
    }

    // MARK: - Sync

    /// Performs incremental sync if we have previous sync state, otherwise does full sync.
    /// Saves all data to local store.
    func sync() async {
        guard !isSyncing else {
            print("[LibraryVM] Sync already in progress, skipping")
            return
        }

        // Create a cancellable task for the sync
        syncTask = Task {
            await performSync()
        }

        // Wait for it to complete
        await syncTask?.value
    }

    /// Cancel the current sync operation
    func cancelSync() {
        print("[LibraryVM] Cancelling sync...")
        syncTask?.cancel()
        syncTask = nil
        isSyncing = false
        syncProgress = nil
        ErrorLogManager.shared.log("Sync cancelled by user", source: "Sync")
    }

    /// Internal sync implementation that checks for cancellation
    private func performSync() async {
        isSyncing = true
        syncProgress = SyncProgress()
        print("[LibraryVM] Starting sync...")

        // Load existing sync state
        let syncState = KeychainHelper.shared.getSyncState()

        do {
            if let lastSync = syncState?.lastSyncAt {
                // We have previous sync state - do incremental sync
                print("[LibraryVM] Doing incremental sync since: \(lastSync)")
                try await incrementalSync(since: lastSync)
            } else {
                // No previous sync - do full sync
                print("[LibraryVM] No previous sync state, doing full sync")
                try await fullSync()
            }

            // Check for cancellation before saving state
            try Task.checkCancellation()

            // Save new sync state
            var newState = syncState ?? SyncState.empty
            let now = SyncState.formatDate(Date())
            newState.lastSyncAt = now
            newState.songsLastSync = now
            newState.albumsLastSync = now
            newState.artistsLastSync = now
            newState.playlistsLastSync = now
            newState.tagsLastSync = now

            try? KeychainHelper.shared.saveSyncState(newState)
            lastSyncAt = Date()

            // Final reload from store after sync (in case any were missed)
            print("[LibraryVM] Sync complete, final reload from store...")
            reloadFromStore()
            print("[LibraryVM] After sync reload: \(songs.count) songs, \(albums.count) albums, \(artists.count) artists")
        } catch is CancellationError {
            print("[LibraryVM] Sync was cancelled")
        } catch {
            print("[LibraryVM] Sync error: \(error)")
        }

        syncProgress = nil
        isSyncing = false
        syncTask = nil
    }

    /// Full sync - fetches all data from API and saves to store
    private func fullSync() async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.syncAllSongs() }
            group.addTask { try await self.syncAllAlbums() }
            group.addTask { try await self.syncAllArtists() }
            group.addTask { try await self.syncAllPlaylists() }
            group.addTask { try await self.syncAllTags() }

            // Wait for all and propagate cancellation
            for try await _ in group {}
        }
    }

    /// Incremental sync - fetches only items updated since the given timestamp
    private func incrementalSync(since timestamp: String) async throws {
        // Fetch and save all updated items in parallel
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.syncSongs(since: timestamp) }
            group.addTask { try await self.syncAlbums(since: timestamp) }
            group.addTask { try await self.syncArtists(since: timestamp) }
            group.addTask { try await self.syncPlaylists(since: timestamp) }
            group.addTask { try await self.syncTags(since: timestamp) }

            for try await _ in group {}
        }

        // Process deletions
        try Task.checkCancellation()
        await processDeletedItems(since: timestamp)
    }

    // MARK: - Full Sync Methods

    /// Fetch all songs from API and save to store progressively (background)
    private func syncAllSongs() async throws {
        guard let syncActor = backgroundSyncActor else {
            print("[LibraryVM] No background sync actor available")
            return
        }

        var currentPage = 1
        var hasMore = true
        var totalLoaded = 0

        print("[LibraryVM] Starting song sync (background)...")

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.songs,
                queryItems: queryItems
            )

            // Save on background thread - this won't block UI
            await syncActor.saveSongs(response.data)
            totalLoaded += response.data.count

            // Update progress on main thread
            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                syncProgress?.songsTotal = meta.total
                syncProgress?.songsLoaded = totalLoaded
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }

            // Refresh from main store periodically (every 5 pages)
            if currentPage % 5 == 0 || !hasMore {
                songs = store.getAllSongs(sortBy: songSortField, ascending: songSortAscending)
            }
            print("[LibraryVM] Fetched page \(currentPage - 1), total: \(totalLoaded)")
        }

        // Final refresh from main store
        songs = store.getAllSongs(sortBy: songSortField, ascending: songSortAscending)
        print("[LibraryVM] Song sync complete, total: \(totalLoaded)")
    }

    /// Fetch all albums from API and save to store progressively (background)
    private func syncAllAlbums() async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var currentPage = 1
        var hasMore = true
        var totalLoaded = 0

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: AlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.albums,
                queryItems: queryItems
            )

            // Save on background thread
            await syncActor.saveAlbums(response.data)
            totalLoaded += response.data.count

            // Update progress
            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                syncProgress?.albumsTotal = meta.total
                syncProgress?.albumsLoaded = totalLoaded
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        albums = store.getAllAlbums()
    }

    /// Fetch all artists from API and save to store progressively (background)
    private func syncAllArtists() async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var currentPage = 1
        var hasMore = true
        var totalLoaded = 0

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: ArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artists,
                queryItems: queryItems
            )

            // Save on background thread
            await syncActor.saveArtists(response.data)
            totalLoaded += response.data.count

            // Update progress
            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                syncProgress?.artistsTotal = meta.total
                syncProgress?.artistsLoaded = totalLoaded
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        artists = store.getAllArtists()
    }

    /// Fetch all playlists from API and save to store progressively (background)
    private func syncAllPlaylists() async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var currentPage = 1
        var hasMore = true
        var totalLoaded = 0

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: PlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlists,
                queryItems: queryItems
            )

            // Save on background thread
            await syncActor.savePlaylists(response.data)
            totalLoaded += response.data.count

            // Update progress
            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                syncProgress?.playlistsTotal = meta.total
                syncProgress?.playlistsLoaded = totalLoaded
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        playlists = store.getAllPlaylists()
    }

    /// Fetch all tags from API and save to store progressively (background)
    private func syncAllTags() async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var currentPage = 1
        var hasMore = true
        var totalLoaded = 0

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize))
            ]

            let response: TagResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.tags,
                queryItems: queryItems
            )

            // Save on background thread
            await syncActor.saveTags(response.data)
            totalLoaded += response.data.count

            // Update progress
            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                syncProgress?.tagsTotal = meta.total
                syncProgress?.tagsLoaded = totalLoaded
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        tags = store.getAllTags()
    }

    // MARK: - Incremental Sync Methods

    /// Fetch songs updated since timestamp and save to store (background)
    private func syncSongs(since timestamp: String) async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var allUpdatedSongs: [Song] = []
        var currentPage = 1
        var hasMore = true

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "updated_since", value: timestamp)
            ]

            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.songs,
                queryItems: queryItems
            )

            allUpdatedSongs.append(contentsOf: response.data)

            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        // Save on background thread
        if !allUpdatedSongs.isEmpty {
            await syncActor.saveSongs(allUpdatedSongs)
        }
    }

    /// Fetch albums updated since timestamp and save to store (background)
    private func syncAlbums(since timestamp: String) async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var allUpdatedAlbums: [Album] = []
        var currentPage = 1
        var hasMore = true

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "updated_since", value: timestamp)
            ]

            let response: AlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.albums,
                queryItems: queryItems
            )

            allUpdatedAlbums.append(contentsOf: response.data)

            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        // Save on background thread
        if !allUpdatedAlbums.isEmpty {
            await syncActor.saveAlbums(allUpdatedAlbums)
        }
    }

    /// Fetch artists updated since timestamp and save to store (background)
    private func syncArtists(since timestamp: String) async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var allUpdatedArtists: [Artist] = []
        var currentPage = 1
        var hasMore = true

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "updated_since", value: timestamp)
            ]

            let response: ArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artists,
                queryItems: queryItems
            )

            allUpdatedArtists.append(contentsOf: response.data)

            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        // Save on background thread
        if !allUpdatedArtists.isEmpty {
            await syncActor.saveArtists(allUpdatedArtists)
        }
    }

    /// Fetch playlists updated since timestamp and save to store (background)
    private func syncPlaylists(since timestamp: String) async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var allUpdatedPlaylists: [Playlist] = []
        var currentPage = 1
        var hasMore = true

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "updated_since", value: timestamp)
            ]

            let response: PlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlists,
                queryItems: queryItems
            )

            allUpdatedPlaylists.append(contentsOf: response.data)

            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        // Save on background thread
        if !allUpdatedPlaylists.isEmpty {
            await syncActor.savePlaylists(allUpdatedPlaylists)
        }
    }

    /// Fetch tags updated since timestamp and save to store (background)
    private func syncTags(since timestamp: String) async throws {
        guard let syncActor = backgroundSyncActor else { return }

        var allUpdatedTags: [Tag] = []
        var currentPage = 1
        var hasMore = true

        while hasMore {
            try Task.checkCancellation()

            let queryItems = [
                URLQueryItem(name: "page", value: String(currentPage)),
                URLQueryItem(name: "per_page", value: String(pageSize)),
                URLQueryItem(name: "updated_since", value: timestamp)
            ]

            let response: TagResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.tags,
                queryItems: queryItems
            )

            allUpdatedTags.append(contentsOf: response.data)

            if let meta = response.meta, let currentPg = meta.currentPage, let lastPg = meta.lastPage {
                hasMore = currentPg < lastPg
                currentPage += 1
            } else {
                hasMore = false
            }
        }

        // Save on background thread
        if !allUpdatedTags.isEmpty {
            await syncActor.saveTags(allUpdatedTags)
        }
    }

    /// Fetch and process deleted items since timestamp (background)
    private func processDeletedItems(since timestamp: String) async {
        guard let syncActor = backgroundSyncActor else { return }

        do {
            let queryItems = [
                URLQueryItem(name: "since", value: timestamp)
            ]

            let response: DeletedItemsResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.deleted,
                queryItems: queryItems
            )

            // Remove from local store on background thread
            await syncActor.deleteRemovedItems(
                songs: response.songs,
                albums: response.albums,
                artists: response.artists,
                playlists: response.playlists,
                tags: response.tags ?? []
            )
        } catch {
            // Deleted endpoint may not be available - log but don't fail sync
            print("Failed to fetch deleted items: \(error.localizedDescription)")
        }
    }

    // MARK: - Sync Status

    /// Get sync status from server
    func getSyncStatus() async -> SyncStatusResponse? {
        do {
            let response: SyncStatusResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.syncStatus
            )
            return response
        } catch {
            print("Failed to get sync status: \(error.localizedDescription)")
            return nil
        }
    }

    /// Check if sync is needed based on server's last library update
    func checkSyncNeeded() async -> Bool {
        guard let status = await getSyncStatus() else { return true }
        guard let serverLastUpdate = status.lastLibraryUpdate,
              let serverDate = SyncState.parseDate(serverLastUpdate) else { return true }

        guard let syncState = KeychainHelper.shared.getSyncState(),
              let lastSyncString = syncState.lastSyncAt,
              let lastSyncDate = SyncState.parseDate(lastSyncString) else { return true }

        return serverDate > lastSyncDate
    }

    /// Clear local sync state and cache (forces full sync on next call)
    func clearSyncState() async {
        print("[LibraryVM] clearSyncState called")
        KeychainHelper.shared.deleteSyncState()
        lastSyncAt = nil

        // Clear cache on background thread
        if let syncActor = backgroundSyncActor {
            await syncActor.clearAll()
        } else {
            store.clearAll()
        }

        // Clear matched song IDs from local library (song IDs will change after resync)
        print("[LibraryVM] Calling LocalLibraryManager.clearAllMatchedSongIds()")
        LocalLibraryManager.shared.clearAllMatchedSongIds()

        // Clear in-memory data
        songs = []
        albums = []
        artists = []
        playlists = []
        tags = []
        print("[LibraryVM] clearSyncState complete")
    }

    // MARK: - Songs (Local-First)

    /// Load songs from local store
    func loadSongs() async {
        isLoadingSongs = true

        // Load from local store
        if songSearchText.isEmpty {
            songs = store.getAllSongs(sortBy: songSortField, ascending: songSortAscending)
        } else {
            songs = store.searchSongs(query: songSearchText, sortBy: songSortField, ascending: songSortAscending)
        }

        // If empty and not syncing, might need initial sync
        if songs.isEmpty && !isSyncing {
            await sync()
        }

        isLoadingSongs = false
    }

    func refreshSongs() async {
        await loadSongs()
    }

    func sortSongs(by field: SongSortField) {
        if songSortField == field {
            songSortAscending.toggle()
        } else {
            songSortField = field
            songSortAscending = true
        }
        // Local sort - no API call needed
        if songSearchText.isEmpty {
            songs = store.getAllSongs(sortBy: songSortField, ascending: songSortAscending)
        } else {
            songs = store.searchSongs(query: songSearchText, sortBy: songSortField, ascending: songSortAscending)
        }
    }

    // MARK: - Albums (Local-First)

    func loadAlbums() async {
        isLoadingAlbums = true
        albums = store.getAllAlbums()

        if albums.isEmpty && !isSyncing {
            await sync()
        }

        isLoadingAlbums = false
    }

    /// Get album from local store, or fetch from API if not found
    func getAlbum(_ id: String) async -> Album? {
        // Try local first
        if let album = store.getAlbum(id) {
            return album
        }

        // Fallback to API
        do {
            let response: SingleAlbumResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.album(id)
            )
            // Save to store
            store.saveAlbums([response.data])
            return response.data
        } catch {
            self.error = "Failed to load album: \(error.localizedDescription)"
            return nil
        }
    }

    /// Get songs for an album from local store
    func getAlbumSongs(_ albumId: String) -> [Song] {
        return store.getSongsByAlbum(albumId)
    }

    // MARK: - Artists (Local-First)

    func loadArtists() async {
        isLoadingArtists = true
        artists = store.getAllArtists()

        if artists.isEmpty && !isSyncing {
            await sync()
        }

        isLoadingArtists = false
    }

    /// Get artist from local store, or fetch from API if not found
    func getArtist(_ id: String) async -> Artist? {
        // Try local first
        if let artist = store.getArtist(id) {
            return artist
        }

        // Fallback to API
        do {
            let response: SingleArtistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.artist(id)
            )
            // Save to store
            store.saveArtists([response.data])
            return response.data
        } catch {
            self.error = "Failed to load artist: \(error.localizedDescription)"
            return nil
        }
    }

    /// Get albums for an artist from local store
    func getArtistAlbums(_ artistId: String) -> [Album] {
        return store.getAlbumsByArtist(artistId)
    }

    /// Get songs for an artist from local store
    func getArtistSongs(_ artistId: String) -> [Song] {
        return store.getSongsByArtist(artistId)
    }

    // MARK: - Playlists (Local-First)

    func loadPlaylists() async {
        isLoadingPlaylists = true
        playlists = store.getAllPlaylists()

        if playlists.isEmpty && !isSyncing {
            await sync()
        }

        isLoadingPlaylists = false
    }

    /// Get playlist from local store, or fetch from API if not found
    func getPlaylist(_ id: String) async -> Playlist? {
        // Try local first
        if let playlist = store.getPlaylist(id) {
            return playlist
        }

        // Fallback to API
        do {
            let response: SinglePlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlist(id)
            )
            // Save to store
            store.savePlaylists([response.data])
            return response.data
        } catch {
            self.error = "Failed to load playlist: \(error.localizedDescription)"
            return nil
        }
    }

    /// Get songs for a playlist from local cache
    /// For smart playlists, evaluates rules against in-memory songs (cached for performance)
    func getPlaylistSongs(_ playlistId: String) -> [Song] {
        // Check if this is a smart playlist
        if let playlist = store.getPlaylist(playlistId), playlist.isSmart {
            return getSmartPlaylistSongs(playlist)
        }
        // Regular playlist - use cached song list
        return store.getPlaylistSongs(playlistId)
    }

    /// Get songs for a playlist, using the provided playlist object directly
    /// Avoids store lookup which may fail if playlist isn't cached yet
    func getPlaylistSongs(for playlist: Playlist) -> [Song] {
        if playlist.isSmart {
            return getSmartPlaylistSongs(playlist)
        }
        return store.getPlaylistSongs(playlist.id)
    }

    /// Evaluate smart playlist rules against songs
    private func getSmartPlaylistSongs(_ playlist: Playlist) -> [Song] {
        // Return cached result if available
        if let cached = smartPlaylistCache[playlist.id] {
            return cached
        }
        // Use in-memory songs if loaded, otherwise fall back to store
        let allSongs = songs.isEmpty ? store.getAllSongs() : songs

        // Debug: print rules
        if let rules = playlist.rules {
            print("[SmartPlaylist] Evaluating '\(playlist.name)' with \(rules.count) rule groups against \(allSongs.count) songs")
            for (i, group) in rules.enumerated() {
                print("  Group \(i): logic=\(group.logic), rules=\(group.rules.count)")
                for rule in group.rules {
                    print("    - field=\(rule.field), operator=\(rule.operator), value=\(rule.value)")
                }
            }
        } else {
            print("[SmartPlaylist] '\(playlist.name)' has no rules")
        }

        let result = playlist.filterSongs(allSongs)
        print("[SmartPlaylist] Result: \(result.count) songs matched")

        // Only cache if we have songs (avoid caching empty results during loading)
        if !allSongs.isEmpty {
            smartPlaylistCache[playlist.id] = result
        }
        return result
    }

    /// Invalidate the smart playlist cache for a specific playlist (e.g., when rules change)
    func invalidateSmartPlaylistCache(_ playlistId: String? = nil) {
        if let id = playlistId {
            smartPlaylistCache.removeValue(forKey: id)
        } else {
            smartPlaylistCache.removeAll()
        }
    }

    /// Fetch playlist songs from API and update local cache
    /// Returns first page immediately, fetches remaining pages in background
    func refreshPlaylistSongs(_ playlistId: String) async -> [Song] {
        do {
            // Fetch first page
            let queryItems = [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "per_page", value: "500")
            ]

            let response: PlaylistSongsResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                queryItems: queryItems
            )

            let firstPageSongs = response.data

            // Save first page immediately
            store.saveSongs(firstPageSongs)

            // Check if there are more pages
            if let meta = response.meta, let currentPage = meta.currentPage, let lastPage = meta.lastPage, currentPage < lastPage {
                // Fetch remaining pages in background
                Task {
                    await fetchRemainingPlaylistSongs(playlistId, firstPageSongs: firstPageSongs, startPage: 2, lastPage: lastPage)
                }
                // Return first page immediately, save partial playlist songs
                store.savePlaylistSongs(playlistId, songs: firstPageSongs)
                return firstPageSongs
            } else {
                // Only one page, save and return
                store.savePlaylistSongs(playlistId, songs: firstPageSongs)
                return firstPageSongs
            }
        } catch {
            self.error = "Failed to load playlist songs: \(error.localizedDescription)"
            return []
        }
    }

    /// Fetches remaining pages of playlist songs in background and updates cache
    private func fetchRemainingPlaylistSongs(_ playlistId: String, firstPageSongs: [Song], startPage: Int, lastPage: Int) async {
        var allSongs = firstPageSongs

        for page in startPage...lastPage {
            do {
                let queryItems = [
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "per_page", value: "500")
                ]

                let response: PlaylistSongsResponse = try await APIClient.shared.request(
                    endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                    queryItems: queryItems
                )

                allSongs.append(contentsOf: response.data)
                store.saveSongs(response.data)
            } catch {
                print("Failed to fetch playlist page \(page): \(error)")
                break
            }
        }

        // Save complete playlist songs
        store.savePlaylistSongs(playlistId, songs: allSongs)
    }

    func createPlaylist(name: String, description: String? = nil, isSmart: Bool = false, rules: [SmartPlaylistRuleGroup]? = nil, songIds: [String]? = nil) async -> Playlist? {
        do {
            let request = CreatePlaylistRequest(
                name: name,
                description: description,
                isSmart: isSmart,
                rules: rules,
                songIds: songIds
            )

            let response: SinglePlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlists,
                method: .post,
                body: request
            )

            // Save to local store
            store.savePlaylists([response.data])

            // Update in-memory array
            playlists.append(response.data)

            return response.data
        } catch {
            self.error = "Failed to create playlist: \(error.localizedDescription)"
            return nil
        }
    }

    func updatePlaylist(_ id: String, name: String? = nil, description: String? = nil, rules: [SmartPlaylistRuleGroup]? = nil) async -> Playlist? {
        do {
            let request = UpdatePlaylistRequest(name: name, description: description, rules: rules)
            let response: SinglePlaylistResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.playlist(id),
                method: .put,
                body: request
            )

            // Update local store
            store.savePlaylists([response.data])

            // Update in-memory array
            if let index = playlists.firstIndex(where: { $0.id == id }) {
                playlists[index] = response.data
            }

            return response.data
        } catch {
            self.error = "Failed to update playlist: \(error.localizedDescription)"
            return nil
        }
    }

    func deletePlaylist(_ id: String) async {
        do {
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.playlist(id),
                method: .delete
            )

            // Remove from local store
            store.deletePlaylist(id)

            // Remove from in-memory array
            playlists.removeAll { $0.id == id }
        } catch {
            self.error = "Failed to delete playlist: \(error.localizedDescription)"
        }
    }

    func addSongsToPlaylist(_ playlistId: String, songIds: [String]) async {
        // Optimistic local update
        store.addSongsToPlaylist(playlistId, songIds: songIds)

        do {
            let request = AddSongsToPlaylistRequest(songIds: songIds)
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                method: .post,
                body: request
            )

            // Fetch updated playlist metadata
            if let updated = await getPlaylist(playlistId) {
                if let index = playlists.firstIndex(where: { $0.id == playlistId }) {
                    playlists[index] = updated
                }
                store.savePlaylists([updated])
            }
        } catch {
            // Revert on failure
            store.removeSongsFromPlaylist(playlistId, songIds: songIds)
            self.error = "Failed to add songs: \(error.localizedDescription)"
        }
    }

    func removeSongsFromPlaylist(_ playlistId: String, songIds: [String]) async {
        // Optimistic local update
        store.removeSongsFromPlaylist(playlistId, songIds: songIds)

        do {
            let request = RemoveSongsFromPlaylistRequest(songIds: songIds)
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                method: .delete,
                body: request
            )

            // Fetch updated playlist metadata
            if let updated = await getPlaylist(playlistId) {
                if let index = playlists.firstIndex(where: { $0.id == playlistId }) {
                    playlists[index] = updated
                }
                store.savePlaylists([updated])
            }
        } catch {
            // Revert on failure - need to re-fetch
            _ = getPlaylistSongs(playlistId)
            self.error = "Failed to remove songs: \(error.localizedDescription)"
        }
    }

    // MARK: - Song Metadata Updates (Admin Only)

    /// Update a single song's metadata
    /// Returns the updated song on success, nil on failure
    func updateSong(_ songId: String, updates: UpdateSongRequest) async -> Song? {
        do {
            let response: SingleSongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.song(songId),
                method: .patch,
                body: updates
            )

            // Save to local store
            store.saveSongs([response.data])

            // Update in-memory array
            if let index = songs.firstIndex(where: { $0.id == songId }) {
                songs[index] = response.data
            }

            return response.data
        } catch {
            self.error = "Failed to update song: \(error.localizedDescription)"
            ErrorLogManager.shared.log("Failed to update song", details: String(describing: error), source: "Metadata")
            return nil
        }
    }

    /// Update tags for a single song (uses separate endpoint)
    func updateSongTags(_ songId: String, addTagIds: [Int], removeTagIds: [Int]) async -> Bool {
        do {
            // Remove tags first if any
            if !removeTagIds.isEmpty {
                let removeRequest = SongTagsRequest(tagIds: removeTagIds)
                try await APIClient.shared.requestVoid(
                    endpoint: APIConfig.Endpoints.songTags(songId),
                    method: .delete,
                    body: removeRequest
                )
            }

            // Add tags if any
            if !addTagIds.isEmpty {
                let addRequest = SongTagsRequest(tagIds: addTagIds)
                let _: SongTagsResponse = try await APIClient.shared.request(
                    endpoint: APIConfig.Endpoints.songTags(songId),
                    method: .post,
                    body: addRequest
                )
            }

            // Refresh the song to get updated tags
            if let song = await refreshSong(songId) {
                store.saveSongs([song])
                if let index = songs.firstIndex(where: { $0.id == songId }) {
                    songs[index] = song
                }
            }

            return true
        } catch {
            self.error = "Failed to update song tags: \(error.localizedDescription)"
            ErrorLogManager.shared.log("Failed to update song tags", details: String(describing: error), source: "Metadata")
            return false
        }
    }

    /// Fetch a single song from API
    private func refreshSong(_ songId: String) async -> Song? {
        do {
            let response: SingleSongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.song(songId)
            )
            return response.data
        } catch {
            return nil
        }
    }

    /// Bulk update multiple songs' metadata
    /// Returns the updated songs on success, empty array on failure
    func bulkUpdateSongs(_ songIds: [String], updates: BulkUpdateSongsRequest) async -> [Song] {
        do {
            let response: BulkUpdateSongsResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.bulkUpdateSongs,
                method: .put,
                body: updates
            )

            // Save to local store
            store.saveSongs(response.data)

            // Update in-memory array
            for updatedSong in response.data {
                if let index = songs.firstIndex(where: { $0.id == updatedSong.id }) {
                    songs[index] = updatedSong
                }
            }

            return response.data
        } catch {
            self.error = "Failed to update songs: \(error.localizedDescription)"
            ErrorLogManager.shared.log("Failed to bulk update songs", details: String(describing: error), source: "Metadata")
            return []
        }
    }

    // MARK: - Delete Songs (Admin Only)

    /// Delete a single song
    func deleteSong(_ songId: String) async -> Bool {
        return await deleteSongs([songId])
    }

    /// Delete multiple songs
    /// Returns true if all deletions succeeded
    func deleteSongs(_ songIds: [String]) async -> Bool {
        var allSucceeded = true

        for songId in songIds {
            do {
                try await APIClient.shared.requestVoid(
                    endpoint: APIConfig.Endpoints.song(songId),
                    method: .delete
                )

                // Remove from local store
                store.deleteSongs([songId])

                // Remove from in-memory array
                songs.removeAll { $0.id == songId }
            } catch {
                allSucceeded = false
                self.error = "Failed to delete song: \(error.localizedDescription)"
                ErrorLogManager.shared.log("Failed to delete song", details: String(describing: error), source: "Delete")
            }
        }

        return allSucceeded
    }

    // MARK: - Tags (Local-First)

    func loadTags() async {
        isLoadingTags = true
        tags = store.getAllTags()

        if tags.isEmpty && !isSyncing {
            await sync()
        }

        isLoadingTags = false
    }

    /// Get songs for a tag from local store
    func getTagSongs(_ tagId: Int) -> [Song] {
        return store.getSongsByTag(tagId)
    }

    // MARK: - Favorites (Optimistic Updates)

    func toggleFavorite(_ song: Song) async {
        let newFavorite = !song.isFavorite

        // Optimistic local update
        store.updateFavorite(songId: song.id, isFavorite: newFavorite)

        // Update in-memory array
        if let index = songs.firstIndex(where: { $0.id == song.id }) {
            songs[index] = song.withFavorite(newFavorite)
        }

        // Push to API in background
        do {
            if newFavorite {
                let request = FavoriteRequest(songId: song.id)
                try await APIClient.shared.requestVoid(
                    endpoint: APIConfig.Endpoints.favorites,
                    method: .post,
                    body: request
                )
            } else {
                try await APIClient.shared.requestVoid(
                    endpoint: "\(APIConfig.Endpoints.favorites)/\(song.id)",
                    method: .delete
                )
            }
        } catch {
            // Revert on failure
            store.updateFavorite(songId: song.id, isFavorite: !newFavorite)
            if let index = songs.firstIndex(where: { $0.id == song.id }) {
                songs[index] = song
            }
            self.error = "Failed to update favorite: \(error.localizedDescription)"
        }
    }
}

enum SongSortField: String, CaseIterable {
    case title = "title"
    case artistName = "artist_name"
    case albumName = "album_name"
    case isFavorite = "is_favorite"
    case length = "length"
    case playCount = "play_count"
    case year = "year"
    case createdAt = "created_at"

    var displayName: String {
        switch self {
        case .title: return "Title"
        case .artistName: return "Artist"
        case .albumName: return "Album"
        case .isFavorite: return "Favorites"
        case .length: return "Duration"
        case .playCount: return "Plays"
        case .year: return "Year"
        case .createdAt: return "Date Added"
        }
    }
}
