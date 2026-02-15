import Foundation

struct Album: Identifiable, Codable, Hashable {
    let id: Int
    let title: String
    let artistId: Int?
    let year: Int?
    let coverPath: String?
    let songCount: Int?
    let totalDuration: Int?
    let createdAt: String?
    let updatedAt: String?

    // Relationships
    let artist: Artist?
    let songs: [Song]?

    enum CodingKeys: String, CodingKey {
        case id, title, year, artist, songs
        case artistId = "artist_id"
        case coverPath = "cover_path"
        case songCount = "song_count"
        case totalDuration = "total_duration"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var displayArtist: String {
        artist?.name ?? "Unknown Artist"
    }

    var coverURL: URL? {
        guard let coverPath = coverPath else { return nil }
        return URL(string: "\(APIConfig.baseURL)/albums/\(id)/cover")
    }
}

struct AlbumResponse: Codable {
    let data: [Album]
    let links: PaginationLinks?
    let meta: PaginationMeta?
}

struct SingleAlbumResponse: Codable {
    let data: Album
}
