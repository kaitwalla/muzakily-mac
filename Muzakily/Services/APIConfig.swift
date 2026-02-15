import Foundation

struct APIConfig {
    // MARK: - Configuration
    // Set your server URL here
    static var baseURL = "https://your-server.com/api/v1"

    // MARK: - Headers
    static let authHeader = "Authorization"
    static let bearerPrefix = "Bearer "
    static let contentType = "Content-Type"
    static let accept = "Accept"
    static let applicationJSON = "application/json"

    // MARK: - Endpoints
    struct Endpoints {
        static let login = "/login"
        static let logout = "/logout"
        static let user = "/user"

        static let songs = "/songs"
        static let albums = "/albums"
        static let artists = "/artists"
        static let playlists = "/playlists"
        static let tags = "/tags"
        static let search = "/search"
        static let favorites = "/favorites"
        static let stats = "/stats"

        static func song(_ id: Int) -> String { "/songs/\(id)" }
        static func songStream(_ id: Int) -> String { "/songs/\(id)/stream" }
        static func album(_ id: Int) -> String { "/albums/\(id)" }
        static func albumCover(_ id: Int) -> String { "/albums/\(id)/cover" }
        static func artist(_ id: Int) -> String { "/artists/\(id)" }
        static func artistImage(_ id: Int) -> String { "/artists/\(id)/image" }
        static func playlist(_ id: Int) -> String { "/playlists/\(id)" }
        static func playlistSongs(_ id: Int) -> String { "/playlists/\(id)/songs" }
        static func playlistCover(_ id: Int) -> String { "/playlists/\(id)/cover" }
        static func tag(_ id: Int) -> String { "/tags/\(id)" }
    }
}
