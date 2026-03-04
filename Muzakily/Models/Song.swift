import Foundation

struct Song: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let artistId: String?
    let artistName: String?
    let artistSlug: String?
    let albumId: String?
    let albumName: String?
    let albumSlug: String?
    let albumCover: String?
    let length: Double
    let track: Int?
    let disc: Int?
    let year: Int?
    let genre: String?
    let audioFormat: String?
    let isFavorite: Bool
    let playCount: Int
    let tags: [Tag]?
    let storagePath: String?  // Full path on server storage (R2/local)
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, length, track, disc, year, genre, tags
        case artistId = "artist_id"
        case artistName = "artist_name"
        case artistSlug = "artist_slug"
        case albumId = "album_id"
        case albumName = "album_name"
        case albumSlug = "album_slug"
        case albumCover = "album_cover"
        case audioFormat = "audio_format"
        case isFavorite = "is_favorite"
        case playCount = "play_count"
        case storagePath = "storage_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    /// Length in seconds as integer (for display)
    var lengthSeconds: Int {
        Int(length)
    }

    var formattedDuration: String {
        let totalSeconds = Int(length)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var displayArtist: String {
        artistName ?? "Unknown Artist"
    }

    var displayAlbum: String {
        albumName ?? "Unknown Album"
    }

    var albumCoverURL: URL? {
        guard let cover = albumCover else { return nil }
        return URL(string: cover)
    }

    /// Convenience initializer for creating placeholder songs (with Double length)
    init(id: String, title: String, length: Double, artistName: String?, albumName: String?) {
        self.id = id
        self.title = title
        self.artistId = nil
        self.artistName = artistName
        self.artistSlug = nil
        self.albumId = nil
        self.albumName = albumName
        self.albumSlug = nil
        self.albumCover = nil
        self.length = length
        self.track = nil
        self.disc = nil
        self.year = nil
        self.genre = nil
        self.audioFormat = nil
        self.isFavorite = false
        self.playCount = 0
        self.tags = nil
        self.storagePath = nil
        self.createdAt = nil
        self.updatedAt = nil
    }

    /// Convenience initializer with integer length (for local songs)
    init(id: String, title: String, lengthInt: Int, artistName: String?, albumName: String?) {
        self.init(id: id, title: title, length: Double(lengthInt), artistName: artistName, albumName: albumName)
    }
}

struct SongResponse: Codable {
    let data: [Song]
    let links: PaginationLinks?
    let meta: PaginationMeta?
}

struct SingleSongResponse: Codable {
    let data: Song
}
