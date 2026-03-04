import Foundation

struct Artist: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let image: String?
    let bio: String?
    let albumCount: Int?
    let songCount: Int?
    let musicbrainzId: String?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, image, bio
        case albumCount = "album_count"
        case songCount = "song_count"
        case musicbrainzId = "musicbrainz_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var imageURL: URL? {
        guard let image = image else { return nil }
        let url = URL(string: image)
        #if DEBUG
        if url == nil { print("[Artist] Malformed image URL: \(image)") }
        #endif
        return url
    }
}

extension Artist {
    /// Convenience initializer for creating placeholder artists
    init(id: String, name: String) {
        self.id = id
        self.name = name
        self.image = nil
        self.bio = nil
        self.albumCount = nil
        self.songCount = nil
        self.musicbrainzId = nil
        self.createdAt = nil
        self.updatedAt = nil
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
