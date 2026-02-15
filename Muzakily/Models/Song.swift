import Foundation

struct Song: Identifiable, Codable, Hashable {
    let id: Int
    let title: String
    let albumId: Int?
    let artistId: Int?
    let trackNumber: Int?
    let discNumber: Int?
    let duration: Int
    let year: Int?
    let genre: String?
    let path: String
    let mimeType: String?
    let size: Int?
    let bitrate: Int?
    let sampleRate: Int?
    let channels: Int?
    let playCount: Int
    let isFavorite: Bool
    let createdAt: String
    let updatedAt: String

    // Relationships
    let album: Album?
    let artist: Artist?
    let tags: [Tag]?

    enum CodingKeys: String, CodingKey {
        case id, title, duration, year, genre, path, size, bitrate, channels, album, artist, tags
        case albumId = "album_id"
        case artistId = "artist_id"
        case trackNumber = "track_number"
        case discNumber = "disc_number"
        case mimeType = "mime_type"
        case sampleRate = "sample_rate"
        case playCount = "play_count"
        case isFavorite = "is_favorite"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var formattedDuration: String {
        let minutes = duration / 60
        let seconds = duration % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var displayArtist: String {
        artist?.name ?? "Unknown Artist"
    }

    var displayAlbum: String {
        album?.title ?? "Unknown Album"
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
