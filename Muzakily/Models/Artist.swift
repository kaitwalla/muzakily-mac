import Foundation

struct Artist: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let bio: String?
    let imagePath: String?
    let songCount: Int?
    let albumCount: Int?
    let createdAt: String?
    let updatedAt: String?

    // Relationships
    let albums: [Album]?
    let songs: [Song]?

    enum CodingKeys: String, CodingKey {
        case id, name, bio, albums, songs
        case imagePath = "image_path"
        case songCount = "song_count"
        case albumCount = "album_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var imageURL: URL? {
        guard imagePath != nil else { return nil }
        return URL(string: "\(APIConfig.baseURL)/artists/\(id)/image")
    }
}

struct ArtistResponse: Codable {
    let data: [Artist]
    let links: PaginationLinks?
    let meta: PaginationMeta?
}

struct SingleArtistResponse: Codable {
    let data: Artist
}
