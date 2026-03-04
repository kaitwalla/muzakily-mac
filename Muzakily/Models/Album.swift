import Foundation

struct Album: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let artistId: String?
    let artistName: String?
    let cover: String?
    let year: Int?
    let songCount: Int?
    let totalLength: Double?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, cover, year
        case artistId = "artist_id"
        case artistName = "artist_name"
        case songCount = "song_count"
        case totalLength = "total_length"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var displayArtist: String {
        artistName ?? "Unknown Artist"
    }

    var coverURL: URL? {
        guard let cover = cover else { return nil }
        return URL(string: cover)
    }

    /// Convenience initializer for creating placeholder albums
    init(id: String, name: String, artistName: String?) {
        self.id = id
        self.name = name
        self.artistId = nil
        self.artistName = artistName
        self.cover = nil
        self.year = nil
        self.songCount = nil
        self.totalLength = nil
        self.createdAt = nil
        self.updatedAt = nil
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
