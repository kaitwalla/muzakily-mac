import Foundation
import SwiftData

/// Manages local database operations for the library cache.
/// This is the single source of truth for library data - views load from here,
/// and sync operations update this store.
@MainActor
class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    private var modelContext: ModelContext?

    private init() {}

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Songs

    /// Get all songs from local cache
    func getAllSongs(sortBy: SongSortField = .title, ascending: Bool = true) -> [Song] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedSong>()
        var needsMemorySort = false

        switch sortBy {
        case .title:
            descriptor.sortBy = [SortDescriptor(\CachedSong.title, order: ascending ? .forward : .reverse)]
        case .artistName:
            descriptor.sortBy = [SortDescriptor(\CachedSong.artistName, order: ascending ? .forward : .reverse)]
        case .albumName:
            descriptor.sortBy = [SortDescriptor(\CachedSong.albumName, order: ascending ? .forward : .reverse)]
        case .isFavorite:
            // Bool sorting not supported by SwiftData FetchDescriptor, sort in memory
            needsMemorySort = true
        case .length:
            descriptor.sortBy = [SortDescriptor(\CachedSong.length, order: ascending ? .forward : .reverse)]
        case .playCount:
            descriptor.sortBy = [SortDescriptor(\CachedSong.playCount, order: ascending ? .forward : .reverse)]
        case .year:
            descriptor.sortBy = [SortDescriptor(\CachedSong.year, order: ascending ? .forward : .reverse)]
        case .createdAt:
            descriptor.sortBy = [SortDescriptor(\CachedSong.createdAt, order: ascending ? .forward : .reverse)]
        }

        do {
            let cached = try context.fetch(descriptor)

            // Batch load all tags to avoid N+1 queries
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            var songs = cached.map { cachedSong -> Song in
                let tagIds = songTagsMap[cachedSong.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }

            // Sort by isFavorite in memory (Bool not supported in FetchDescriptor)
            if needsMemorySort && sortBy == .isFavorite {
                songs.sort { ascending ? (!$0.isFavorite && $1.isFavorite) : ($0.isFavorite && !$1.isFavorite) }
            }

            return songs
        } catch {
            print("Failed to fetch songs: \(error)")
            return []
        }
    }

    /// Batch load all tags into a dictionary for fast lookup
    private func getAllTagsMap() -> [Int: Tag] {
        guard let context = modelContext else { return [:] }

        let descriptor = FetchDescriptor<CachedTag>()
        do {
            let cached = try context.fetch(descriptor)
            return Dictionary(uniqueKeysWithValues: cached.map { ($0.id, $0.toTag()) })
        } catch {
            return [:]
        }
    }

    /// Batch load all song-tag associations into a dictionary
    private func getAllSongTagsMap() -> [String: [Int]] {
        guard let context = modelContext else { return [:] }

        let descriptor = FetchDescriptor<CachedSongTag>()
        do {
            let cached = try context.fetch(descriptor)
            var map: [String: [Int]] = [:]
            for songTag in cached {
                map[songTag.songId, default: []].append(songTag.tagId)
            }
            return map
        } catch {
            return [:]
        }
    }

    /// Get songs filtered by search text
    func searchSongs(query: String, sortBy: SongSortField = .title, ascending: Bool = true) -> [Song] {
        guard let context = modelContext, !query.isEmpty else {
            return getAllSongs(sortBy: sortBy, ascending: ascending)
        }

        let lowercased = query.lowercased()

        var descriptor = FetchDescriptor<CachedSong>()
        var needsMemorySort = false

        switch sortBy {
        case .title:
            descriptor.sortBy = [SortDescriptor(\CachedSong.title, order: ascending ? .forward : .reverse)]
        case .artistName:
            descriptor.sortBy = [SortDescriptor(\CachedSong.artistName, order: ascending ? .forward : .reverse)]
        case .albumName:
            descriptor.sortBy = [SortDescriptor(\CachedSong.albumName, order: ascending ? .forward : .reverse)]
        case .isFavorite:
            // Bool sorting not supported by SwiftData FetchDescriptor, sort in memory
            needsMemorySort = true
        case .length:
            descriptor.sortBy = [SortDescriptor(\CachedSong.length, order: ascending ? .forward : .reverse)]
        case .playCount:
            descriptor.sortBy = [SortDescriptor(\CachedSong.playCount, order: ascending ? .forward : .reverse)]
        case .year:
            descriptor.sortBy = [SortDescriptor(\CachedSong.year, order: ascending ? .forward : .reverse)]
        case .createdAt:
            descriptor.sortBy = [SortDescriptor(\CachedSong.createdAt, order: ascending ? .forward : .reverse)]
        }

        do {
            let all = try context.fetch(descriptor)
            let filtered = all.filter { song in
                song.title.lowercased().contains(lowercased) ||
                (song.artistName?.lowercased().contains(lowercased) ?? false) ||
                (song.albumName?.lowercased().contains(lowercased) ?? false)
            }

            // Batch load tags only for filtered songs
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            var songs = filtered.map { cachedSong -> Song in
                let tagIds = songTagsMap[cachedSong.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }

            // Sort by isFavorite in memory (Bool not supported in FetchDescriptor)
            if needsMemorySort && sortBy == .isFavorite {
                songs.sort { ascending ? (!$0.isFavorite && $1.isFavorite) : ($0.isFavorite && !$1.isFavorite) }
            }

            return songs
        } catch {
            print("Failed to search songs: \(error)")
            return []
        }
    }

    /// Get songs by album ID
    func getSongsByAlbum(_ albumId: String) -> [Song] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.albumId == albumId }
        )
        descriptor.sortBy = [
            SortDescriptor(\CachedSong.disc, order: .forward),
            SortDescriptor(\CachedSong.track, order: .forward)
        ]

        do {
            let cached = try context.fetch(descriptor)
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            return cached.map { cachedSong in
                let tagIds = songTagsMap[cachedSong.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }
        } catch {
            print("Failed to fetch album songs: \(error)")
            return []
        }
    }

    /// Get songs by artist ID
    func getSongsByArtist(_ artistId: String) -> [Song] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.artistId == artistId }
        )
        descriptor.sortBy = [SortDescriptor(\CachedSong.title, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            return cached.map { cachedSong in
                let tagIds = songTagsMap[cachedSong.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }
        } catch {
            print("Failed to fetch artist songs: \(error)")
            return []
        }
    }

    /// Get songs by tag ID
    func getSongsByTag(_ tagId: Int) -> [Song] {
        guard let context = modelContext else { return [] }

        // First get song IDs from the pivot table
        let tagDescriptor = FetchDescriptor<CachedSongTag>(
            predicate: #Predicate { $0.tagId == tagId }
        )

        do {
            let songTags = try context.fetch(tagDescriptor)
            let songIds = Set(songTags.map { $0.songId })

            if songIds.isEmpty { return [] }

            // Fetch all songs and filter - SwiftData doesn't support IN predicates with sets
            // This is a known limitation; the filter is done in-memory but we only transform
            // the matching songs, which is still efficient for the common case
            let songsDescriptor = FetchDescriptor<CachedSong>()
            let allSongs = try context.fetch(songsDescriptor)
            let filtered = allSongs.filter { songIds.contains($0.id) }

            // Batch load tags for just the filtered songs
            let tagMap = getAllTagsMap()
            let songTagsMapAll = getAllSongTagsMap()

            return filtered.map { cachedSong in
                let tagIdsList = songTagsMapAll[cachedSong.id] ?? []
                let tags: [Tag]? = tagIdsList.isEmpty ? nil : tagIdsList.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }
        } catch {
            print("Failed to fetch tag songs: \(error)")
            return []
        }
    }

    /// Get favorite songs
    func getFavorites() -> [Song] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.isFavorite == true }
        )
        descriptor.sortBy = [SortDescriptor(\CachedSong.title, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            return cached.map { cachedSong in
                let tagIds = songTagsMap[cachedSong.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cachedSong.toSong(tags: tags)
            }
        } catch {
            print("Failed to fetch favorites: \(error)")
            return []
        }
    }

    /// Get a single song by ID
    func getSong(_ id: String) -> Song? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.id == id }
        )

        do {
            if let cached = try context.fetch(descriptor).first {
                // For single song, use direct lookup (acceptable)
                return cached.toSong(tags: getTagsForSong(cached.id))
            }
        } catch {
            print("Failed to fetch song: \(error)")
        }
        return nil
    }

    /// Save or update songs in the local cache
    func saveSongs(_ songs: [Song]) {
        guard let context = modelContext else { return }

        for song in songs {
            let descriptor = FetchDescriptor<CachedSong>(
                predicate: #Predicate { $0.id == song.id }
            )

            do {
                if let existing = try context.fetch(descriptor).first {
                    existing.update(from: song)
                } else {
                    let cached = CachedSong.from(song)
                    context.insert(cached)
                }

                // Update song tags
                if let tags = song.tags {
                    saveSongTags(song.id, tagIds: tags.map { $0.id })
                }
            } catch {
                print("Failed to save song: \(error)")
            }
        }

        try? context.save()
    }

    /// Update a single song's favorite status
    func updateFavorite(songId: String, isFavorite: Bool) {
        guard let context = modelContext else { return }

        let descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.id == songId }
        )

        do {
            if let song = try context.fetch(descriptor).first {
                song.isFavorite = isFavorite
                song.syncedAt = Date()
                try context.save()
            }
        } catch {
            print("Failed to update favorite: \(error)")
        }
    }

    /// Increment a song's play count
    func incrementPlayCount(songId: String) {
        guard let context = modelContext else { return }

        let descriptor = FetchDescriptor<CachedSong>(
            predicate: #Predicate { $0.id == songId }
        )

        do {
            if let song = try context.fetch(descriptor).first {
                song.playCount += 1
                song.syncedAt = Date()
                try context.save()
            }
        } catch {
            print("Failed to increment play count: \(error)")
        }
    }

    /// Delete songs by IDs
    func deleteSongs(_ ids: [String]) {
        guard let context = modelContext else { return }

        for id in ids {
            let descriptor = FetchDescriptor<CachedSong>(
                predicate: #Predicate { $0.id == id }
            )

            do {
                if let song = try context.fetch(descriptor).first {
                    context.delete(song)
                }
            } catch {
                print("Failed to delete song: \(error)")
            }
        }

        try? context.save()
    }

    /// Check if we have any songs cached
    func hasSongs() -> Bool {
        guard let context = modelContext else { return false }

        var descriptor = FetchDescriptor<CachedSong>()
        descriptor.fetchLimit = 1

        do {
            // Use fetch with limit 1 instead of fetchCount (which ignores fetchLimit)
            let result = try context.fetch(descriptor)
            return !result.isEmpty
        } catch {
            return false
        }
    }

    // MARK: - Albums

    /// Get all albums from local cache
    func getAllAlbums() -> [Album] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedAlbum>()
        descriptor.sortBy = [SortDescriptor(\CachedAlbum.name, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            return cached.map { $0.toAlbum() }
        } catch {
            print("Failed to fetch albums: \(error)")
            return []
        }
    }

    /// Get albums by artist ID
    func getAlbumsByArtist(_ artistId: String) -> [Album] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedAlbum>(
            predicate: #Predicate { $0.artistId == artistId }
        )
        descriptor.sortBy = [SortDescriptor(\CachedAlbum.year, order: .reverse)]

        do {
            let cached = try context.fetch(descriptor)
            return cached.map { $0.toAlbum() }
        } catch {
            print("Failed to fetch artist albums: \(error)")
            return []
        }
    }

    /// Get a single album by ID
    func getAlbum(_ id: String) -> Album? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<CachedAlbum>(
            predicate: #Predicate { $0.id == id }
        )

        do {
            return try context.fetch(descriptor).first?.toAlbum()
        } catch {
            print("Failed to fetch album: \(error)")
            return nil
        }
    }

    /// Save or update albums in the local cache
    func saveAlbums(_ albums: [Album]) {
        guard let context = modelContext else { return }

        for album in albums {
            let descriptor = FetchDescriptor<CachedAlbum>(
                predicate: #Predicate { $0.id == album.id }
            )

            do {
                if let existing = try context.fetch(descriptor).first {
                    existing.update(from: album)
                } else {
                    let cached = CachedAlbum.from(album)
                    context.insert(cached)
                }
            } catch {
                print("Failed to save album: \(error)")
            }
        }

        try? context.save()
    }

    /// Delete albums by IDs
    func deleteAlbums(_ ids: [String]) {
        guard let context = modelContext else { return }

        for id in ids {
            let descriptor = FetchDescriptor<CachedAlbum>(
                predicate: #Predicate { $0.id == id }
            )

            do {
                if let album = try context.fetch(descriptor).first {
                    context.delete(album)
                }
            } catch {
                print("Failed to delete album: \(error)")
            }
        }

        try? context.save()
    }

    // MARK: - Artists

    /// Get all artists from local cache
    func getAllArtists() -> [Artist] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedArtist>()
        descriptor.sortBy = [SortDescriptor(\CachedArtist.name, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            return cached.map { $0.toArtist() }
        } catch {
            print("Failed to fetch artists: \(error)")
            return []
        }
    }

    /// Get a single artist by ID
    func getArtist(_ id: String) -> Artist? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<CachedArtist>(
            predicate: #Predicate { $0.id == id }
        )

        do {
            return try context.fetch(descriptor).first?.toArtist()
        } catch {
            print("Failed to fetch artist: \(error)")
            return nil
        }
    }

    /// Save or update artists in the local cache
    func saveArtists(_ artists: [Artist]) {
        guard let context = modelContext else { return }

        for artist in artists {
            let descriptor = FetchDescriptor<CachedArtist>(
                predicate: #Predicate { $0.id == artist.id }
            )

            do {
                if let existing = try context.fetch(descriptor).first {
                    existing.update(from: artist)
                } else {
                    let cached = CachedArtist.from(artist)
                    context.insert(cached)
                }
            } catch {
                print("Failed to save artist: \(error)")
            }
        }

        try? context.save()
    }

    /// Delete artists by IDs
    func deleteArtists(_ ids: [String]) {
        guard let context = modelContext else { return }

        for id in ids {
            let descriptor = FetchDescriptor<CachedArtist>(
                predicate: #Predicate { $0.id == id }
            )

            do {
                if let artist = try context.fetch(descriptor).first {
                    context.delete(artist)
                }
            } catch {
                print("Failed to delete artist: \(error)")
            }
        }

        try? context.save()
    }

    // MARK: - Playlists

    /// Get all playlists from local cache
    func getAllPlaylists() -> [Playlist] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedPlaylist>()
        descriptor.sortBy = [SortDescriptor(\CachedPlaylist.name, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            return cached.map { $0.toPlaylist() }
        } catch {
            print("Failed to fetch playlists: \(error)")
            return []
        }
    }

    /// Get a single playlist by ID
    func getPlaylist(_ id: String) -> Playlist? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<CachedPlaylist>(
            predicate: #Predicate { $0.id == id }
        )

        do {
            return try context.fetch(descriptor).first?.toPlaylist()
        } catch {
            print("Failed to fetch playlist: \(error)")
            return nil
        }
    }

    /// Get songs for a playlist
    func getPlaylistSongs(_ playlistId: String) -> [Song] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedPlaylistSong>(
            predicate: #Predicate { $0.playlistId == playlistId }
        )
        descriptor.sortBy = [SortDescriptor(\CachedPlaylistSong.position, order: .forward)]

        do {
            let playlistSongs = try context.fetch(descriptor)
            let songIds = playlistSongs.map { $0.songId }

            if songIds.isEmpty { return [] }

            // Batch fetch all songs at once instead of N+1 queries
            let songsDescriptor = FetchDescriptor<CachedSong>()
            let allSongs = try context.fetch(songsDescriptor)
            let songMap = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })

            // Batch load tags
            let tagMap = getAllTagsMap()
            let songTagsMap = getAllSongTagsMap()

            // Return songs in playlist order
            return songIds.compactMap { songId -> Song? in
                guard let cached = songMap[songId] else { return nil }
                let tagIds = songTagsMap[cached.id] ?? []
                let tags: [Tag]? = tagIds.isEmpty ? nil : tagIds.compactMap { tagMap[$0] }
                return cached.toSong(tags: tags)
            }
        } catch {
            print("Failed to fetch playlist songs: \(error)")
            return []
        }
    }

    /// Check if a playlist has songs cached
    func hasPlaylistSongs(_ playlistId: String) -> Bool {
        guard let context = modelContext else { return false }

        var descriptor = FetchDescriptor<CachedPlaylistSong>(
            predicate: #Predicate { $0.playlistId == playlistId }
        )
        descriptor.fetchLimit = 1

        do {
            // Use fetch with limit 1 instead of fetchCount (which ignores fetchLimit)
            let result = try context.fetch(descriptor)
            return !result.isEmpty
        } catch {
            return false
        }
    }

    /// Save or update playlists in the local cache
    func savePlaylists(_ playlists: [Playlist]) {
        guard let context = modelContext else { return }

        for playlist in playlists {
            let descriptor = FetchDescriptor<CachedPlaylist>(
                predicate: #Predicate { $0.id == playlist.id }
            )

            do {
                if let existing = try context.fetch(descriptor).first {
                    existing.update(from: playlist)
                } else {
                    let cached = CachedPlaylist.from(playlist)
                    context.insert(cached)
                }
            } catch {
                print("Failed to save playlist: \(error)")
            }
        }

        try? context.save()
    }

    /// Save playlist songs (replaces existing)
    func savePlaylistSongs(_ playlistId: String, songs: [Song]) {
        guard let context = modelContext else { return }

        // Delete existing playlist songs
        let deleteDescriptor = FetchDescriptor<CachedPlaylistSong>(
            predicate: #Predicate { $0.playlistId == playlistId }
        )

        do {
            let existing = try context.fetch(deleteDescriptor)
            for item in existing {
                context.delete(item)
            }
        } catch {
            print("Failed to delete existing playlist songs: \(error)")
        }

        // Add new playlist songs
        for (index, song) in songs.enumerated() {
            let playlistSong = CachedPlaylistSong(
                playlistId: playlistId,
                songId: song.id,
                position: index
            )
            context.insert(playlistSong)
        }

        try? context.save()
    }

    /// Add songs to a playlist
    func addSongsToPlaylist(_ playlistId: String, songIds: [String]) {
        guard let context = modelContext else { return }

        // Get current max position
        var descriptor = FetchDescriptor<CachedPlaylistSong>(
            predicate: #Predicate { $0.playlistId == playlistId }
        )
        descriptor.sortBy = [SortDescriptor(\CachedPlaylistSong.position, order: .reverse)]
        descriptor.fetchLimit = 1

        var nextPosition = 0
        do {
            if let last = try context.fetch(descriptor).first {
                nextPosition = last.position + 1
            }
        } catch {
            print("Failed to get max position: \(error)")
        }

        // Add new songs
        for songId in songIds {
            let playlistSong = CachedPlaylistSong(
                playlistId: playlistId,
                songId: songId,
                position: nextPosition
            )
            context.insert(playlistSong)
            nextPosition += 1
        }

        try? context.save()
    }

    /// Remove songs from a playlist
    func removeSongsFromPlaylist(_ playlistId: String, songIds: [String]) {
        guard let context = modelContext else { return }

        for songId in songIds {
            let compositeId = "\(playlistId):\(songId)"
            let descriptor = FetchDescriptor<CachedPlaylistSong>(
                predicate: #Predicate { $0.compositeId == compositeId }
            )

            do {
                if let item = try context.fetch(descriptor).first {
                    context.delete(item)
                }
            } catch {
                print("Failed to remove song from playlist: \(error)")
            }
        }

        try? context.save()
    }

    /// Delete a playlist and its songs
    func deletePlaylist(_ id: String) {
        guard let context = modelContext else { return }

        // Delete playlist songs
        let songsDescriptor = FetchDescriptor<CachedPlaylistSong>(
            predicate: #Predicate { $0.playlistId == id }
        )

        do {
            let songs = try context.fetch(songsDescriptor)
            for song in songs {
                context.delete(song)
            }
        } catch {
            print("Failed to delete playlist songs: \(error)")
        }

        // Delete playlist
        let playlistDescriptor = FetchDescriptor<CachedPlaylist>(
            predicate: #Predicate { $0.id == id }
        )

        do {
            if let playlist = try context.fetch(playlistDescriptor).first {
                context.delete(playlist)
            }
        } catch {
            print("Failed to delete playlist: \(error)")
        }

        try? context.save()
    }

    // MARK: - Tags

    /// Get all tags from local cache
    func getAllTags() -> [Tag] {
        guard let context = modelContext else { return [] }

        var descriptor = FetchDescriptor<CachedTag>()
        descriptor.sortBy = [SortDescriptor(\CachedTag.name, order: .forward)]

        do {
            let cached = try context.fetch(descriptor)
            return cached.map { $0.toTag() }
        } catch {
            print("Failed to fetch tags: \(error)")
            return []
        }
    }

    /// Get tags for a song
    func getTagsForSong(_ songId: String) -> [Tag]? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<CachedSongTag>(
            predicate: #Predicate { $0.songId == songId }
        )

        do {
            let songTags = try context.fetch(descriptor)
            if songTags.isEmpty { return nil }

            let tagIds = Set(songTags.map { $0.tagId })

            // SwiftData doesn't support IN predicates with sets, so we fetch all tags
            // and filter in-memory. For typical tag counts (<100), this is acceptable.
            // This function is primarily used for single-song lookups where batching
            // via getAllTagsMap() would be less efficient.
            let tagsDescriptor = FetchDescriptor<CachedTag>()
            let allTags = try context.fetch(tagsDescriptor)
            let filtered = allTags.filter { tagIds.contains($0.id) }

            return filtered.isEmpty ? nil : filtered.map { $0.toTag() }
        } catch {
            print("Failed to fetch tags for song: \(error)")
            return nil
        }
    }

    /// Save or update tags in the local cache
    func saveTags(_ tags: [Tag]) {
        guard let context = modelContext else { return }

        for tag in tags {
            let descriptor = FetchDescriptor<CachedTag>(
                predicate: #Predicate { $0.id == tag.id }
            )

            do {
                if let existing = try context.fetch(descriptor).first {
                    existing.update(from: tag)
                } else {
                    let cached = CachedTag.from(tag)
                    context.insert(cached)
                }
            } catch {
                print("Failed to save tag: \(error)")
            }
        }

        try? context.save()
    }

    /// Save song-tag associations
    func saveSongTags(_ songId: String, tagIds: [Int]) {
        guard let context = modelContext else { return }

        // Delete existing associations
        let deleteDescriptor = FetchDescriptor<CachedSongTag>(
            predicate: #Predicate { $0.songId == songId }
        )

        do {
            let existing = try context.fetch(deleteDescriptor)
            for item in existing {
                context.delete(item)
            }
        } catch {
            print("Failed to delete existing song tags: \(error)")
        }

        // Add new associations
        for tagId in tagIds {
            let songTag = CachedSongTag(songId: songId, tagId: tagId)
            context.insert(songTag)
        }

        try? context.save()
    }

    /// Delete tags by IDs
    func deleteTags(_ ids: [Int]) {
        guard let context = modelContext else { return }

        for id in ids {
            let descriptor = FetchDescriptor<CachedTag>(
                predicate: #Predicate { $0.id == id }
            )

            do {
                if let tag = try context.fetch(descriptor).first {
                    context.delete(tag)
                }
            } catch {
                print("Failed to delete tag: \(error)")
            }
        }

        try? context.save()
    }

    // MARK: - Bulk Operations

    /// Delete removed items from sync
    func deleteRemovedItems(songs: [String], albums: [String], artists: [String], playlists: [String], tags: [Int]) {
        if !songs.isEmpty {
            deleteSongs(songs)
        }
        if !albums.isEmpty {
            deleteAlbums(albums)
        }
        if !artists.isEmpty {
            deleteArtists(artists)
        }
        if !playlists.isEmpty {
            for id in playlists {
                deletePlaylist(id)
            }
        }
        if !tags.isEmpty {
            deleteTags(tags)
        }
    }

    /// Clear all cached data (for logout or full resync)
    func clearAll() {
        guard let context = modelContext else { return }

        do {
            try context.delete(model: CachedSong.self)
            try context.delete(model: CachedAlbum.self)
            try context.delete(model: CachedArtist.self)
            try context.delete(model: CachedPlaylist.self)
            try context.delete(model: CachedPlaylistSong.self)
            try context.delete(model: CachedTag.self)
            try context.delete(model: CachedSongTag.self)
            try context.save()
        } catch {
            print("Failed to clear cache: \(error)")
        }
    }

    /// Get count of cached songs
    func songCount() -> Int {
        guard let context = modelContext else { return 0 }

        let descriptor = FetchDescriptor<CachedSong>()
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    /// Get count of cached albums
    func albumCount() -> Int {
        guard let context = modelContext else { return 0 }

        let descriptor = FetchDescriptor<CachedAlbum>()
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    /// Get count of cached artists
    func artistCount() -> Int {
        guard let context = modelContext else { return 0 }

        let descriptor = FetchDescriptor<CachedArtist>()
        return (try? context.fetchCount(descriptor)) ?? 0
    }
}
