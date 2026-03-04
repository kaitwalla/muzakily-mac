import Foundation

struct Tag: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let slug: String
    let color: String?
    let songCount: Int?
    let parentId: Int?
    let children: [Tag]?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, slug, color, children
        case songCount = "song_count"
        case parentId = "parent_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var hasChildren: Bool {
        !(children?.isEmpty ?? true)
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
