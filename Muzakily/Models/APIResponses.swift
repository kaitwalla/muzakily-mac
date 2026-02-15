import Foundation

// MARK: - Pagination

struct PaginationLinks: Codable {
    let first: String?
    let last: String?
    let prev: String?
    let next: String?
}

struct PaginationMeta: Codable {
    let currentPage: Int
    let from: Int?
    let lastPage: Int
    let perPage: Int
    let to: Int?
    let total: Int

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
    let token: String
    let user: User
}

struct User: Codable, Identifiable {
    let id: Int
    let name: String
    let email: String
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, email
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

// MARK: - Stream

struct StreamResponse: Codable {
    let url: String
    let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case url
        case expiresAt = "expires_at"
    }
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
    let songId: Int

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
