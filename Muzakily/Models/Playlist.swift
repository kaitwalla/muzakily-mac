import Foundation

struct Playlist: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let slug: String?
    let description: String?
    let cover: String?
    let isSmart: Bool
    let rules: [SmartPlaylistRuleGroup]?
    let songCount: Int?
    let totalLength: Double?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, slug, description, cover, rules
        case isSmart = "is_smart"
        case songCount = "song_count"
        case totalLength = "total_length"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        slug = try container.decodeIfPresent(String.self, forKey: .slug)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        cover = try container.decodeIfPresent(String.self, forKey: .cover)
        isSmart = try container.decodeIfPresent(Bool.self, forKey: .isSmart) ?? false
        rules = try container.decodeIfPresent([SmartPlaylistRuleGroup].self, forKey: .rules)
        songCount = try container.decodeIfPresent(Int.self, forKey: .songCount)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)

        // Handle total_length as either Double or String
        if let doubleValue = try? container.decodeIfPresent(Double.self, forKey: .totalLength) {
            totalLength = doubleValue
        } else if let stringValue = try? container.decodeIfPresent(String.self, forKey: .totalLength) {
            totalLength = Double(stringValue)
        } else {
            totalLength = nil
        }
    }

    init(
        id: String,
        name: String,
        slug: String? = nil,
        description: String? = nil,
        cover: String? = nil,
        isSmart: Bool = false,
        rules: [SmartPlaylistRuleGroup]? = nil,
        songCount: Int? = nil,
        totalLength: Double? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.description = description
        self.cover = cover
        self.isSmart = isSmart
        self.rules = rules
        self.songCount = songCount
        self.totalLength = totalLength
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var coverURL: URL? {
        guard let cover = cover else { return nil }
        return URL(string: cover)
    }

    var formattedDuration: String {
        guard let totalLength = totalLength else { return "" }
        return Self.formatDuration(totalLength)
    }

    /// Formats a duration in seconds to a human-readable string (days, hours, minutes)
    static func formatDuration(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds)
        let days = totalSeconds / 86400
        let hours = (totalSeconds % 86400) / 3600
        let minutes = (totalSeconds % 3600) / 60

        if days > 0 {
            if hours > 0 {
                return "\(days) day\(days == 1 ? "" : "s") \(hours) hr"
            }
            return "\(days) day\(days == 1 ? "" : "s")"
        }
        if hours > 0 {
            return "\(hours) hr \(minutes) min"
        }
        return "\(minutes) min"
    }
}

struct SmartPlaylistRuleGroup: Codable, Hashable {
    let logic: String // "and" or "or"
    let rules: [SmartPlaylistRule]
}

struct SmartPlaylistRule: Codable, Hashable, Identifiable {
    let id: UUID
    let field: String
    let `operator`: String
    let value: SmartPlaylistRuleValue

    enum CodingKeys: String, CodingKey {
        case field
        case `operator`
        case value
    }

    init(field: String, operator: String, value: SmartPlaylistRuleValue) {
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
        self.value = try container.decode(SmartPlaylistRuleValue.self, forKey: .value)
    }
}

/// Smart playlist rule values can be various types
enum SmartPlaylistRuleValue: Codable, Hashable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case intArray([Int])
    case stringArray([String])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        // Check for null first
        if container.decodeNil() {
            self = .null
            return
        }

        // Try scalar types first, then arrays
        // Note: Bool must be checked before Int since Bool can decode as Int in some cases
        if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            self = .double(doubleValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let stringArray = try? container.decode([String].self), !stringArray.isEmpty {
            // Check string array before int array to avoid empty array ambiguity
            self = .stringArray(stringArray)
        } else if let intArray = try? container.decode([Int].self) {
            // Int array last - includes empty arrays which default to int
            self = .intArray(intArray)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "SmartPlaylistRuleValue: unsupported JSON type"
                )
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .intArray(let value):
            try container.encode(value)
        case .stringArray(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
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

struct PlaylistSongsResponse: Codable {
    let data: [Song]
    let meta: PaginationMeta?
}

struct CreatePlaylistRequest: Codable {
    let name: String
    let description: String?
    let isSmart: Bool
    let rules: [SmartPlaylistRuleGroup]?
    let songIds: [String]?

    enum CodingKeys: String, CodingKey {
        case name, description, rules
        case isSmart = "is_smart"
        case songIds = "song_ids"
    }
}

struct UpdatePlaylistRequest: Codable {
    let name: String?
    let description: String?
    let rules: [SmartPlaylistRuleGroup]?

    enum CodingKeys: String, CodingKey {
        case name, description, rules
    }

    init(name: String? = nil, description: String? = nil, rules: [SmartPlaylistRuleGroup]? = nil) {
        self.name = name
        self.description = description
        self.rules = rules
    }
}

struct AddSongsToPlaylistRequest: Codable {
    let songIds: [String]
    let position: Int?

    enum CodingKeys: String, CodingKey {
        case songIds = "song_ids"
        case position
    }

    init(songIds: [String], position: Int? = nil) {
        self.songIds = songIds
        self.position = position
    }
}

struct RemoveSongsFromPlaylistRequest: Codable {
    let songIds: [String]

    enum CodingKeys: String, CodingKey {
        case songIds = "song_ids"
    }
}

// MARK: - Local Smart Playlist Evaluation

extension SmartPlaylistRule {
    /// Evaluates this rule against a song locally
    func matches(_ song: Song) -> Bool {
        switch field {
        case "title":
            return matchesString(song.title)
        case "artist_name":
            return matchesString(song.artistName ?? "")
        case "album_name":
            return matchesString(song.albumName ?? "")
        case "genre":
            return matchesString(song.genre ?? "")
        case "year":
            return matchesNumber(song.year)
        case "play_count":
            return matchesNumber(song.playCount)
        case "is_favorite":
            return matchesFavorite(song.isFavorite)
        case "tag":
            return matchesTag(song.tags ?? [])
        default:
            return false
        }
    }

    private func matchesString(_ fieldValue: String) -> Bool {
        guard case .string(let ruleValue) = value else { return false }
        let fieldLower = fieldValue.lowercased()
        let ruleLower = ruleValue.lowercased()

        switch `operator` {
        case "contains":
            return fieldLower.contains(ruleLower)
        case "equals":
            return fieldLower == ruleLower
        case "starts_with":
            return fieldLower.hasPrefix(ruleLower)
        case "ends_with":
            return fieldLower.hasSuffix(ruleLower)
        default:
            return false
        }
    }

    private func matchesNumber(_ fieldValue: Int?) -> Bool {
        guard let fieldValue = fieldValue else { return false }

        switch `operator` {
        case "equals":
            if case .int(let ruleValue) = value {
                return fieldValue == ruleValue
            }
        case "greater_than":
            if case .int(let ruleValue) = value {
                return fieldValue > ruleValue
            }
        case "less_than":
            if case .int(let ruleValue) = value {
                return fieldValue < ruleValue
            }
        case "between":
            if case .intArray(let range) = value, range.count >= 2 {
                return fieldValue >= range[0] && fieldValue <= range[1]
            }
        default:
            break
        }
        return false
    }

    private func matchesFavorite(_ isFavorite: Bool) -> Bool {
        // Extract the expected favorite value from the rule
        let expectedValue: Bool
        if case .bool(let v) = value {
            expectedValue = v
        } else {
            // Default to true for backwards compatibility
            expectedValue = true
        }

        switch `operator` {
        case "is":
            return isFavorite == expectedValue
        case "is_not":
            return isFavorite != expectedValue
        default:
            return false
        }
    }

    private func matchesTag(_ tags: [Tag]) -> Bool {
        let tagNames = Set(tags.map { $0.name.lowercased() })

        var ruleTagName: String?
        if case .string(let name) = value {
            ruleTagName = name.lowercased()
        }

        guard let tagName = ruleTagName else { return false }

        switch `operator` {
        case "has", "contains":
            return tagNames.contains(tagName)
        case "has_not":
            return !tagNames.contains(tagName)
        default:
            return false
        }
    }
}

extension SmartPlaylistRuleGroup {
    /// Evaluates this rule group against a song locally
    func matches(_ song: Song) -> Bool {
        if rules.isEmpty { return true }

        if logic == "or" {
            return rules.contains { $0.matches(song) }
        } else {
            // "and" logic (default)
            return rules.allSatisfy { $0.matches(song) }
        }
    }
}

extension Playlist {
    /// Filters songs locally using smart playlist rules
    /// Returns all songs if not a smart playlist or no rules defined
    func filterSongs(_ songs: [Song]) -> [Song] {
        guard isSmart, let ruleGroups = rules, !ruleGroups.isEmpty else {
            return songs
        }

        return songs.filter { song in
            // All rule groups must match (groups are AND'd together)
            ruleGroups.allSatisfy { $0.matches(song) }
        }
    }
}
