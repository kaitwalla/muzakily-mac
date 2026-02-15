import Foundation

struct Playlist: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let description: String?
    let coverPath: String?
    let isSmart: Bool
    let rules: SmartPlaylistRules?
    let songCount: Int?
    let totalDuration: Int?
    let createdAt: String?
    let updatedAt: String?

    // Relationships
    let songs: [Song]?

    enum CodingKeys: String, CodingKey {
        case id, name, description, rules, songs
        case coverPath = "cover_path"
        case isSmart = "is_smart"
        case songCount = "song_count"
        case totalDuration = "total_duration"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var coverURL: URL? {
        guard coverPath != nil else { return nil }
        return URL(string: "\(APIConfig.baseURL)/playlists/\(id)/cover")
    }

    var formattedDuration: String {
        guard let totalDuration = totalDuration else { return "" }
        let hours = totalDuration / 3600
        let minutes = (totalDuration % 3600) / 60
        if hours > 0 {
            return "\(hours) hr \(minutes) min"
        }
        return "\(minutes) min"
    }
}

struct SmartPlaylistRules: Codable, Hashable {
    let matchType: String // "all" or "any"
    let rules: [SmartPlaylistRule]

    enum CodingKeys: String, CodingKey {
        case matchType = "match_type"
        case rules
    }
}

struct SmartPlaylistRule: Codable, Hashable, Identifiable {
    let id: UUID
    let field: String
    let `operator`: String
    let value: String

    enum CodingKeys: String, CodingKey {
        case field
        case `operator`
        case value
    }

    init(field: String, operator: String, value: String) {
        self.id = UUID()
        self.field = field
        self.operator = `operator`
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.field = try container.decode(String.self, forKey: .field)
        self.operator = try container.decode(String.self, forKey: .operator)
        self.value = try container.decode(String.self, forKey: .value)
    }
}

struct PlaylistResponse: Codable {
    let data: [Playlist]
    let links: PaginationLinks?
    let meta: PaginationMeta?
}

struct SinglePlaylistResponse: Codable {
    let data: Playlist
}

struct CreatePlaylistRequest: Codable {
    let name: String
    let description: String?
    let isSmart: Bool
    let rules: SmartPlaylistRules?

    enum CodingKeys: String, CodingKey {
        case name, description, rules
        case isSmart = "is_smart"
    }
}

struct AddSongsToPlaylistRequest: Codable {
    let songIds: [Int]

    enum CodingKeys: String, CodingKey {
        case songIds = "song_ids"
    }
}
