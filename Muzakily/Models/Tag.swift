import Foundation

struct Tag: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let color: String?
    let songCount: Int?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, color
        case songCount = "song_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct TagResponse: Codable {
    let data: [Tag]
    let links: PaginationLinks?
    let meta: PaginationMeta?
}

struct SingleTagResponse: Codable {
    let data: Tag
}
