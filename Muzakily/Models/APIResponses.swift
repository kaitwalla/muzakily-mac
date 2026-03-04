import Foundation

// MARK: - Pagination

struct PaginationLinks: Codable {
    let first: String?
    let last: String?
    let prev: String?
    let next: String?
}

struct PaginationMeta: Codable {
    let currentPage: Int?
    let from: Int?
    let lastPage: Int?
    let perPage: Int?
    let to: Int?
    let total: Int?

    enum CodingKeys: String, CodingKey {
        case currentPage = "current_page"
        case from
        case lastPage = "last_page"
        case perPage = "per_page"
        case to
        case total
    }
}

// MARK: - Authentication

struct LoginRequest: Codable {
    let email: String
    let password: String
    let deviceName: String

    enum CodingKeys: String, CodingKey {
        case email, password
        case deviceName = "device_name"
    }
}

struct LoginResponse: Codable {
    let data: LoginData

    struct LoginData: Codable {
        let token: String
        let user: User
    }

    var token: String { data.token }
    var user: User { data.user }
}

struct UserResponse: Codable {
    let data: User
}

struct User: Codable, Identifiable {
    let id: Int
    let uuid: String?
    let name: String
    let email: String
    let role: String?  // Optional to handle missing field gracefully
    let isAdminFlag: Bool?  // Some APIs return is_admin directly
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, uuid, name, email, role
        case isAdminFlag = "is_admin"
        case createdAt = "created_at"
    }

    /// Convenience property to check if user is admin
    var isAdmin: Bool {
        // Check explicit is_admin flag first, then role (case-insensitive)
        isAdminFlag ?? (role?.lowercased() == "admin")
    }
}

// MARK: - Stream

struct StreamResponse: Codable {
    let data: StreamData

    struct StreamData: Codable {
        let url: String
        let audioFormat: String?
        let audioLength: Double?

        enum CodingKeys: String, CodingKey {
            case url
            case audioFormat = "audio_format"
            case audioLength = "audio_length"
        }
    }

    var url: String { data.url }
}

// MARK: - Search

struct SearchResponse: Codable {
    let songs: [Song]?
    let albums: [Album]?
    let artists: [Artist]?
    let playlists: [Playlist]?
}

// MARK: - Favorites

struct FavoriteRequest: Codable {
    let songId: String

    enum CodingKeys: String, CodingKey {
        case songId = "song_id"
    }
}

// MARK: - Statistics

struct LibraryStats: Codable {
    let songCount: Int
    let albumCount: Int
    let artistCount: Int
    let playlistCount: Int
    let totalDuration: Int

    enum CodingKeys: String, CodingKey {
        case songCount = "song_count"
        case albumCount = "album_count"
        case artistCount = "artist_count"
        case playlistCount = "playlist_count"
        case totalDuration = "total_duration"
    }
}

// MARK: - API Error

struct APIError: Codable, Error {
    let message: String
    let errors: [String: [String]]?
}

enum NetworkError: LocalizedError {
    case invalidURL
    case noData
    case decodingError(Error)
    case serverError(Int, String?)
    case unauthorized
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .noData:
            return "No data received"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .serverError(let code, let message):
            return message ?? "Server error: \(code)"
        case .unauthorized:
            return "Unauthorized - please log in again"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Sync

/// Response from /sync/status endpoint
struct SyncStatusResponse: Codable {
    let lastLibraryUpdate: String?
    let counts: SyncCounts?

    enum CodingKeys: String, CodingKey {
        case lastLibraryUpdate = "last_library_update"
        case counts
    }
}

struct SyncCounts: Codable {
    let songs: Int
    let albums: Int
    let artists: Int
    let playlists: Int
}

/// Response from /deleted endpoint
struct DeletedItemsResponse: Codable {
    let songs: [String]
    let albums: [String]
    let artists: [String]
    let playlists: [String]
    let tags: [Int]?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        songs = try container.decodeIfPresent([String].self, forKey: .songs) ?? []
        albums = try container.decodeIfPresent([String].self, forKey: .albums) ?? []
        artists = try container.decodeIfPresent([String].self, forKey: .artists) ?? []
        playlists = try container.decodeIfPresent([String].self, forKey: .playlists) ?? []
        tags = try container.decodeIfPresent([Int].self, forKey: .tags)
    }

    enum CodingKeys: String, CodingKey {
        case songs, albums, artists, playlists, tags
    }
}

/// Local sync state stored in Keychain
struct SyncState: Codable {
    var lastSyncAt: String?
    var songsLastSync: String?
    var albumsLastSync: String?
    var artistsLastSync: String?
    var playlistsLastSync: String?
    var tagsLastSync: String?

    static var empty: SyncState {
        SyncState()
    }

    /// ISO 8601 date formatter for sync timestamps
    static let dateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// Format a Date as ISO 8601 string for API requests
    static func formatDate(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    /// Parse an ISO 8601 string to Date
    static func parseDate(_ string: String) -> Date? {
        dateFormatter.date(from: string)
    }
}
