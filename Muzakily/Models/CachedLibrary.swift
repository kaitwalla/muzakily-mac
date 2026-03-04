import Foundation
import SwiftData

// MARK: - Cached Song

@Model
final class CachedSong {
    @Attribute(.unique) var id: String
    var title: String
    var artistId: String?
    var artistName: String?
    var artistSlug: String?
    var albumId: String?
    var albumName: String?
    var albumSlug: String?
    var albumCover: String?
    var length: Double
    var track: Int?
    var disc: Int?
    var year: Int?
    var genre: String?
    var audioFormat: String?
    var isFavorite: Bool
    var playCount: Int
    var createdAt: String?
    var updatedAt: String?

    /// For efficient sync queries
    var syncedAt: Date

    init(
        id: String,
        title: String,
        artistId: String? = nil,
        artistName: String? = nil,
        artistSlug: String? = nil,
        albumId: String? = nil,
        albumName: String? = nil,
        albumSlug: String? = nil,
        albumCover: String? = nil,
        length: Double,
        track: Int? = nil,
        disc: Int? = nil,
        year: Int? = nil,
        genre: String? = nil,
        audioFormat: String? = nil,
        isFavorite: Bool = false,
        playCount: Int = 0,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        syncedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.artistId = artistId
        self.artistName = artistName
        self.artistSlug = artistSlug
        self.albumId = albumId
        self.albumName = albumName
        self.albumSlug = albumSlug
        self.albumCover = albumCover
        self.length = length
        self.track = track
        self.disc = disc
        self.year = year
        self.genre = genre
        self.audioFormat = audioFormat
        self.isFavorite = isFavorite
        self.playCount = playCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.syncedAt = syncedAt
    }

    /// Convert to Song struct for views
    func toSong(tags: [Tag]? = nil) -> Song {
        Song(
            id: id,
            title: title,
            artistId: artistId,
            artistName: artistName,
            artistSlug: artistSlug,
            albumId: albumId,
            albumName: albumName,
            albumSlug: albumSlug,
            albumCover: albumCover,
            length: length,
            track: track,
            disc: disc,
            year: year,
            genre: genre,
            audioFormat: audioFormat,
            isFavorite: isFavorite,
            playCount: playCount,
            tags: tags,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Update from Song struct
    func update(from song: Song) {
        title = song.title
        artistId = song.artistId
        artistName = song.artistName
        artistSlug = song.artistSlug
        albumId = song.albumId
        albumName = song.albumName
        albumSlug = song.albumSlug
        albumCover = song.albumCover
        length = song.length
        track = song.track
        disc = song.disc
        year = song.year
        genre = song.genre
        audioFormat = song.audioFormat
        isFavorite = song.isFavorite
        playCount = song.playCount
        createdAt = song.createdAt
        updatedAt = song.updatedAt
        syncedAt = Date()
    }
}

// MARK: - Cached Album

@Model
final class CachedAlbum {
    @Attribute(.unique) var id: String
    var name: String
    var artistId: String?
    var artistName: String?
    var cover: String?
    var year: Int?
    var songCount: Int?
    var totalLength: Double?
    var createdAt: String?
    var updatedAt: String?

    var syncedAt: Date

    init(
        id: String,
        name: String,
        artistId: String? = nil,
        artistName: String? = nil,
        cover: String? = nil,
        year: Int? = nil,
        songCount: Int? = nil,
        totalLength: Double? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        syncedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.artistId = artistId
        self.artistName = artistName
        self.cover = cover
        self.year = year
        self.songCount = songCount
        self.totalLength = totalLength
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.syncedAt = syncedAt
    }

    /// Convert to Album struct for views
    func toAlbum() -> Album {
        Album(
            id: id,
            name: name,
            artistId: artistId,
            artistName: artistName,
            cover: cover,
            year: year,
            songCount: songCount,
            totalLength: totalLength,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Update from Album struct
    func update(from album: Album) {
        name = album.name
        artistId = album.artistId
        artistName = album.artistName
        cover = album.cover
        year = album.year
        songCount = album.songCount
        totalLength = album.totalLength
        createdAt = album.createdAt
        updatedAt = album.updatedAt
        syncedAt = Date()
    }
}

// MARK: - Cached Artist

@Model
final class CachedArtist {
    @Attribute(.unique) var id: String
    var name: String
    var image: String?
    var bio: String?
    var albumCount: Int?
    var songCount: Int?
    var musicbrainzId: String?
    var createdAt: String?
    var updatedAt: String?

    var syncedAt: Date

    init(
        id: String,
        name: String,
        image: String? = nil,
        bio: String? = nil,
        albumCount: Int? = nil,
        songCount: Int? = nil,
        musicbrainzId: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        syncedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.image = image
        self.bio = bio
        self.albumCount = albumCount
        self.songCount = songCount
        self.musicbrainzId = musicbrainzId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.syncedAt = syncedAt
    }

    /// Convert to Artist struct for views
    func toArtist() -> Artist {
        Artist(
            id: id,
            name: name,
            image: image,
            bio: bio,
            albumCount: albumCount,
            songCount: songCount,
            musicbrainzId: musicbrainzId,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Update from Artist struct
    func update(from artist: Artist) {
        name = artist.name
        image = artist.image
        bio = artist.bio
        albumCount = artist.albumCount
        songCount = artist.songCount
        musicbrainzId = artist.musicbrainzId
        createdAt = artist.createdAt
        updatedAt = artist.updatedAt
        syncedAt = Date()
    }
}

// MARK: - Cached Playlist

@Model
final class CachedPlaylist {
    @Attribute(.unique) var id: String
    var name: String
    var slug: String?
    var playlistDescription: String?
    var cover: String?
    var isSmart: Bool
    var rulesJSON: Data?  // Store rules as JSON
    var songCount: Int?
    var totalLength: Double?
    var createdAt: String?
    var updatedAt: String?

    var syncedAt: Date

    init(
        id: String,
        name: String,
        slug: String? = nil,
        playlistDescription: String? = nil,
        cover: String? = nil,
        isSmart: Bool = false,
        rulesJSON: Data? = nil,
        songCount: Int? = nil,
        totalLength: Double? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        syncedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.playlistDescription = playlistDescription
        self.cover = cover
        self.isSmart = isSmart
        self.rulesJSON = rulesJSON
        self.songCount = songCount
        self.totalLength = totalLength
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.syncedAt = syncedAt
    }

    /// Convert to Playlist struct for views
    func toPlaylist() -> Playlist {
        var rules: [SmartPlaylistRuleGroup]?
        if let rulesJSON = rulesJSON {
            rules = try? JSONDecoder().decode([SmartPlaylistRuleGroup].self, from: rulesJSON)
        }

        return Playlist(
            id: id,
            name: name,
            slug: slug,
            description: playlistDescription,
            cover: cover,
            isSmart: isSmart,
            rules: rules,
            songCount: songCount,
            totalLength: totalLength,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Update from Playlist struct
    func update(from playlist: Playlist) {
        name = playlist.name
        slug = playlist.slug
        playlistDescription = playlist.description
        cover = playlist.cover
        isSmart = playlist.isSmart
        if let rules = playlist.rules {
            rulesJSON = try? JSONEncoder().encode(rules)
        } else {
            rulesJSON = nil
        }
        songCount = playlist.songCount
        totalLength = playlist.totalLength
        createdAt = playlist.createdAt
        updatedAt = playlist.updatedAt
        syncedAt = Date()
    }
}

// MARK: - Cached Playlist Song (pivot table)

@Model
final class CachedPlaylistSong {
    @Attribute(.unique) var compositeId: String  // "playlistId:songId"
    var playlistId: String
    var songId: String
    var position: Int

    var syncedAt: Date

    init(playlistId: String, songId: String, position: Int, syncedAt: Date = Date()) {
        self.compositeId = "\(playlistId):\(songId)"
        self.playlistId = playlistId
        self.songId = songId
        self.position = position
        self.syncedAt = syncedAt
    }
}

// MARK: - Cached Tag

@Model
final class CachedTag {
    @Attribute(.unique) var id: Int
    var name: String
    var slug: String
    var color: String?
    var songCount: Int?
    var parentId: Int?
    var childrenJSON: Data?  // Store children as JSON
    var createdAt: String?
    var updatedAt: String?

    var syncedAt: Date

    init(
        id: Int,
        name: String,
        slug: String,
        color: String? = nil,
        songCount: Int? = nil,
        parentId: Int? = nil,
        childrenJSON: Data? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        syncedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.color = color
        self.songCount = songCount
        self.parentId = parentId
        self.childrenJSON = childrenJSON
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.syncedAt = syncedAt
    }

    /// Convert to Tag struct for views
    func toTag() -> Tag {
        var children: [Tag]?
        if let childrenJSON = childrenJSON {
            children = try? JSONDecoder().decode([Tag].self, from: childrenJSON)
        }

        return Tag(
            id: id,
            name: name,
            slug: slug,
            color: color,
            songCount: songCount,
            parentId: parentId,
            children: children,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Update from Tag struct
    func update(from tag: Tag) {
        name = tag.name
        slug = tag.slug
        color = tag.color
        songCount = tag.songCount
        parentId = tag.parentId
        if let children = tag.children {
            childrenJSON = try? JSONEncoder().encode(children)
        } else {
            childrenJSON = nil
        }
        createdAt = tag.createdAt
        updatedAt = tag.updatedAt
        syncedAt = Date()
    }
}

// MARK: - Cached Song Tag (pivot table)

@Model
final class CachedSongTag {
    @Attribute(.unique) var compositeId: String  // "songId:tagId"
    var songId: String
    var tagId: Int

    init(songId: String, tagId: Int) {
        self.compositeId = "\(songId):\(tagId)"
        self.songId = songId
        self.tagId = tagId
    }
}

// MARK: - Song Extension for Full Initializer

extension Song {
    /// Full initializer for creating Song from cached data
    init(
        id: String,
        title: String,
        artistId: String?,
        artistName: String?,
        artistSlug: String?,
        albumId: String?,
        albumName: String?,
        albumSlug: String?,
        albumCover: String?,
        length: Double,
        track: Int?,
        disc: Int?,
        year: Int?,
        genre: String?,
        audioFormat: String?,
        isFavorite: Bool,
        playCount: Int,
        tags: [Tag]?,
        storagePath: String? = nil,
        createdAt: String?,
        updatedAt: String?
    ) {
        self.id = id
        self.title = title
        self.artistId = artistId
        self.artistName = artistName
        self.artistSlug = artistSlug
        self.albumId = albumId
        self.albumName = albumName
        self.albumSlug = albumSlug
        self.albumCover = albumCover
        self.length = length
        self.track = track
        self.disc = disc
        self.year = year
        self.genre = genre
        self.audioFormat = audioFormat
        self.isFavorite = isFavorite
        self.playCount = playCount
        self.tags = tags
        self.storagePath = storagePath
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Create a copy with updated favorite status
    func withFavorite(_ isFavorite: Bool) -> Song {
        Song(
            id: id,
            title: title,
            artistId: artistId,
            artistName: artistName,
            artistSlug: artistSlug,
            albumId: albumId,
            albumName: albumName,
            albumSlug: albumSlug,
            albumCover: albumCover,
            length: length,
            track: track,
            disc: disc,
            year: year,
            genre: genre,
            audioFormat: audioFormat,
            isFavorite: isFavorite,
            playCount: playCount,
            tags: tags,
            storagePath: storagePath,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// Create a copy with updated play count
    func withPlayCount(_ playCount: Int) -> Song {
        Song(
            id: id,
            title: title,
            artistId: artistId,
            artistName: artistName,
            artistSlug: artistSlug,
            albumId: albumId,
            albumName: albumName,
            albumSlug: albumSlug,
            albumCover: albumCover,
            length: length,
            track: track,
            disc: disc,
            year: year,
            genre: genre,
            audioFormat: audioFormat,
            isFavorite: isFavorite,
            playCount: playCount,
            tags: tags,
            storagePath: storagePath,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

// MARK: - Album Extension for Full Initializer

extension Album {
    /// Full initializer for creating Album from cached data
    init(
        id: String,
        name: String,
        artistId: String?,
        artistName: String?,
        cover: String?,
        year: Int?,
        songCount: Int?,
        totalLength: Double?,
        createdAt: String?,
        updatedAt: String?
    ) {
        self.id = id
        self.name = name
        self.artistId = artistId
        self.artistName = artistName
        self.cover = cover
        self.year = year
        self.songCount = songCount
        self.totalLength = totalLength
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Artist Extension
// Note: Artist uses Swift's auto-generated memberwise initializer

// MARK: - Playlist Extension
// Note: Playlist uses Swift's auto-generated memberwise initializer

// MARK: - Tag Extension
// Note: Tag uses Swift's auto-generated memberwise initializer

// MARK: - CachedSong Factory

extension CachedSong {
    /// Create from Song struct
    static func from(_ song: Song) -> CachedSong {
        CachedSong(
            id: song.id,
            title: song.title,
            artistId: song.artistId,
            artistName: song.artistName,
            artistSlug: song.artistSlug,
            albumId: song.albumId,
            albumName: song.albumName,
            albumSlug: song.albumSlug,
            albumCover: song.albumCover,
            length: song.length,
            track: song.track,
            disc: song.disc,
            year: song.year,
            genre: song.genre,
            audioFormat: song.audioFormat,
            isFavorite: song.isFavorite,
            playCount: song.playCount,
            createdAt: song.createdAt,
            updatedAt: song.updatedAt
        )
    }
}

// MARK: - CachedAlbum Factory

extension CachedAlbum {
    /// Create from Album struct
    static func from(_ album: Album) -> CachedAlbum {
        CachedAlbum(
            id: album.id,
            name: album.name,
            artistId: album.artistId,
            artistName: album.artistName,
            cover: album.cover,
            year: album.year,
            songCount: album.songCount,
            totalLength: album.totalLength,
            createdAt: album.createdAt,
            updatedAt: album.updatedAt
        )
    }
}

// MARK: - CachedArtist Factory

extension CachedArtist {
    /// Create from Artist struct
    static func from(_ artist: Artist) -> CachedArtist {
        CachedArtist(
            id: artist.id,
            name: artist.name,
            image: artist.image,
            bio: artist.bio,
            albumCount: artist.albumCount,
            songCount: artist.songCount,
            musicbrainzId: artist.musicbrainzId,
            createdAt: artist.createdAt,
            updatedAt: artist.updatedAt
        )
    }
}

// MARK: - CachedPlaylist Factory

extension CachedPlaylist {
    /// Create from Playlist struct
    static func from(_ playlist: Playlist) -> CachedPlaylist {
        var rulesJSON: Data?
        if let rules = playlist.rules {
            rulesJSON = try? JSONEncoder().encode(rules)
        }

        return CachedPlaylist(
            id: playlist.id,
            name: playlist.name,
            slug: playlist.slug,
            playlistDescription: playlist.description,
            cover: playlist.cover,
            isSmart: playlist.isSmart,
            rulesJSON: rulesJSON,
            songCount: playlist.songCount,
            totalLength: playlist.totalLength,
            createdAt: playlist.createdAt,
            updatedAt: playlist.updatedAt
        )
    }
}

// MARK: - CachedTag Factory

extension CachedTag {
    /// Create from Tag struct
    static func from(_ tag: Tag) -> CachedTag {
        var childrenJSON: Data?
        if let children = tag.children {
            childrenJSON = try? JSONEncoder().encode(children)
        }

        return CachedTag(
            id: tag.id,
            name: tag.name,
            slug: tag.slug,
            color: tag.color,
            songCount: tag.songCount,
            parentId: tag.parentId,
            childrenJSON: childrenJSON,
            createdAt: tag.createdAt,
            updatedAt: tag.updatedAt
        )
    }
}
