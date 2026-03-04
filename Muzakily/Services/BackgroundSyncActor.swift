import Foundation
import SwiftData

/// Background actor for performing heavy sync operations off the main thread.
/// Uses SwiftData's ModelActor to safely access the database from a background context.
@ModelActor
actor BackgroundSyncActor {

    // MARK: - Songs

    func saveSongs(_ songs: [Song]) {
        for song in songs {
            let predicate = #Predicate<CachedSong> { $0.id == song.id }
            let descriptor = FetchDescriptor(predicate: predicate)

            do {
                if let existing = try modelContext.fetch(descriptor).first {
                    existing.update(from: song)
                } else {
                    let cached = CachedSong.from(song)
                    modelContext.insert(cached)
                }

                // Save song tags
                if let tags = song.tags {
                    saveSongTags(song.id, tagIds: tags.map { $0.id })
                }
            } catch {
                print("[BackgroundSync] Failed to save song: \(error)")
            }
        }

        try? modelContext.save()
    }

    private func saveSongTags(_ songId: String, tagIds: [Int]) {
        // Delete existing associations
        let deletePredicate = #Predicate<CachedSongTag> { $0.songId == songId }
        let deleteDescriptor = FetchDescriptor(predicate: deletePredicate)

        do {
            let existing = try modelContext.fetch(deleteDescriptor)
            for item in existing {
                modelContext.delete(item)
            }
        } catch {
            print("[BackgroundSync] Failed to delete existing song tags: \(error)")
        }

        // Add new associations
        for tagId in tagIds {
            let songTag = CachedSongTag(songId: songId, tagId: tagId)
            modelContext.insert(songTag)
        }
    }

    // MARK: - Albums

    func saveAlbums(_ albums: [Album]) {
        for album in albums {
            let predicate = #Predicate<CachedAlbum> { $0.id == album.id }
            let descriptor = FetchDescriptor(predicate: predicate)

            do {
                if let existing = try modelContext.fetch(descriptor).first {
                    existing.update(from: album)
                } else {
                    let cached = CachedAlbum.from(album)
                    modelContext.insert(cached)
                }
            } catch {
                print("[BackgroundSync] Failed to save album: \(error)")
            }
        }

        try? modelContext.save()
    }

    // MARK: - Artists

    func saveArtists(_ artists: [Artist]) {
        for artist in artists {
            let predicate = #Predicate<CachedArtist> { $0.id == artist.id }
            let descriptor = FetchDescriptor(predicate: predicate)

            do {
                if let existing = try modelContext.fetch(descriptor).first {
                    existing.update(from: artist)
                } else {
                    let cached = CachedArtist.from(artist)
                    modelContext.insert(cached)
                }
            } catch {
                print("[BackgroundSync] Failed to save artist: \(error)")
            }
        }

        try? modelContext.save()
    }

    // MARK: - Playlists

    func savePlaylists(_ playlists: [Playlist]) {
        for playlist in playlists {
            let predicate = #Predicate<CachedPlaylist> { $0.id == playlist.id }
            let descriptor = FetchDescriptor(predicate: predicate)

            do {
                if let existing = try modelContext.fetch(descriptor).first {
                    existing.update(from: playlist)
                } else {
                    let cached = CachedPlaylist.from(playlist)
                    modelContext.insert(cached)
                }
            } catch {
                print("[BackgroundSync] Failed to save playlist: \(error)")
            }
        }

        try? modelContext.save()
    }

    // MARK: - Tags

    func saveTags(_ tags: [Tag]) {
        for tag in tags {
            let predicate = #Predicate<CachedTag> { $0.id == tag.id }
            let descriptor = FetchDescriptor(predicate: predicate)

            do {
                if let existing = try modelContext.fetch(descriptor).first {
                    existing.update(from: tag)
                } else {
                    let cached = CachedTag.from(tag)
                    modelContext.insert(cached)
                }
            } catch {
                print("[BackgroundSync] Failed to save tag: \(error)")
            }
        }

        try? modelContext.save()
    }

    // MARK: - Bulk Delete

    func deleteRemovedItems(songs: [String], albums: [String], artists: [String], playlists: [String], tags: [Int]) {
        // Delete songs
        for id in songs {
            let predicate = #Predicate<CachedSong> { $0.id == id }
            let descriptor = FetchDescriptor(predicate: predicate)
            if let song = try? modelContext.fetch(descriptor).first {
                modelContext.delete(song)
            }
        }

        // Delete albums
        for id in albums {
            let predicate = #Predicate<CachedAlbum> { $0.id == id }
            let descriptor = FetchDescriptor(predicate: predicate)
            if let album = try? modelContext.fetch(descriptor).first {
                modelContext.delete(album)
            }
        }

        // Delete artists
        for id in artists {
            let predicate = #Predicate<CachedArtist> { $0.id == id }
            let descriptor = FetchDescriptor(predicate: predicate)
            if let artist = try? modelContext.fetch(descriptor).first {
                modelContext.delete(artist)
            }
        }

        // Delete playlists and their songs
        for id in playlists {
            // Delete playlist songs first
            let songsPredicate = #Predicate<CachedPlaylistSong> { $0.playlistId == id }
            let songsDescriptor = FetchDescriptor(predicate: songsPredicate)
            if let playlistSongs = try? modelContext.fetch(songsDescriptor) {
                for ps in playlistSongs {
                    modelContext.delete(ps)
                }
            }

            // Delete playlist
            let predicate = #Predicate<CachedPlaylist> { $0.id == id }
            let descriptor = FetchDescriptor(predicate: predicate)
            if let playlist = try? modelContext.fetch(descriptor).first {
                modelContext.delete(playlist)
            }
        }

        // Delete tags
        for id in tags {
            let predicate = #Predicate<CachedTag> { $0.id == id }
            let descriptor = FetchDescriptor(predicate: predicate)
            if let tag = try? modelContext.fetch(descriptor).first {
                modelContext.delete(tag)
            }
        }

        try? modelContext.save()
    }

    // MARK: - Clear All

    func clearAll() {
        do {
            try modelContext.delete(model: CachedSong.self)
            try modelContext.delete(model: CachedAlbum.self)
            try modelContext.delete(model: CachedArtist.self)
            try modelContext.delete(model: CachedPlaylist.self)
            try modelContext.delete(model: CachedPlaylistSong.self)
            try modelContext.delete(model: CachedTag.self)
            try modelContext.delete(model: CachedSongTag.self)
            try modelContext.save()
        } catch {
            print("[BackgroundSync] Failed to clear all: \(error)")
        }
    }
}
