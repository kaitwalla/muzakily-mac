import Foundation

struct APIConfig {
    // MARK: - Configuration
    // Set your server URL here
    static var baseURL = "https://your-server.com/api/v1"

    // MARK: - Pusher Configuration
    // These should match your Laravel .env PUSHER_* values
    // Set fallback values here if your server doesn't have a /config endpoint

    // Fallback values (set these to your Pusher credentials)
    static let pusherKeyFallback = ""  // e.g., "your-pusher-key"
    static let pusherClusterFallback = "mt1"

    static var pusherKey: String {
        let key = KeychainHelper.shared.getPusherKey() ?? pusherKeyFallback
        #if DEBUG
        if key.isEmpty {
            print("⚠️ [APIConfig] Pusher key is empty. Set pusherKeyFallback or configure via /config endpoint.")
        }
        #endif
        return key
    }
    static var pusherCluster: String {
        KeychainHelper.shared.getPusherCluster() ?? pusherClusterFallback
    }

    // MARK: - Headers
    static let authHeader = "Authorization"
    static let bearerPrefix = "Bearer "
    static let contentType = "Content-Type"
    static let accept = "Accept"
    static let applicationJSON = "application/json"

    // MARK: - Endpoints
    struct Endpoints {
        static let login = "/auth/login"
        static let logout = "/auth/logout"
        static let user = "/auth/me"

        static let songs = "/songs"
        static let albums = "/albums"
        static let artists = "/artists"
        static let playlists = "/playlists"
        static let tags = "/tags"
        static let search = "/search"
        static let favorites = "/favorites"
        static let stats = "/stats"

        /// Sanitize ID for URL path to prevent path traversal
        private static func sanitizedId(_ id: String) -> String {
            id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        }

        // Song endpoints (UUID string IDs)
        static func song(_ id: String) -> String { "/songs/\(sanitizedId(id))" }
        static func songStream(_ id: String) -> String { "/songs/\(sanitizedId(id))/stream" }
        static func songDownload(_ id: String) -> String { "/songs/\(sanitizedId(id))/download" }
        static func songTags(_ id: String) -> String { "/songs/\(sanitizedId(id))/tags" }
        static let bulkUpdateSongs = "/songs/bulk"

        // Album endpoints (UUID string IDs)
        static func album(_ id: String) -> String { "/albums/\(sanitizedId(id))" }
        static func albumSongs(_ id: String) -> String { "/albums/\(sanitizedId(id))/songs" }
        static func albumCover(_ id: String) -> String { "/albums/\(sanitizedId(id))/cover" }

        // Artist endpoints (UUID string IDs)
        static func artist(_ id: String) -> String { "/artists/\(sanitizedId(id))" }
        static func artistAlbums(_ id: String) -> String { "/artists/\(sanitizedId(id))/albums" }
        static func artistSongs(_ id: String) -> String { "/artists/\(sanitizedId(id))/songs" }

        // Playlist endpoints (UUID string IDs)
        static func playlist(_ id: String) -> String { "/playlists/\(sanitizedId(id))" }
        static func playlistSongs(_ id: String) -> String { "/playlists/\(sanitizedId(id))/songs" }
        static func playlistCover(_ id: String) -> String { "/playlists/\(sanitizedId(id))/cover" }

        // Tag endpoints (integer IDs)
        static func tag(_ id: Int) -> String { "/tags/\(id)" }
        static func tagSongs(_ id: Int) -> String { "/tags/\(id)/songs" }

        // Remotes (Multi-Device Remote Control)
        static let devices = "/player/devices"  // API endpoint stays the same
        static func device(_ id: String) -> String { "/player/devices/\(sanitizedId(id))" }
        static let deviceCommands = "/player/control"
        static let playerState = "/player/state"
        static let playerSync = "/player/sync"

        // Interactions
        static let recordPlay = "/interactions/play"

        // Admin
        static let adminLibraryScan = "/admin/library/scan"
        static let adminLibraryScanStatus = "/admin/library/scan/status"

        // Upload
        static let upload = "/upload"

        // Sync
        static let syncStatus = "/sync/status"
        static let deleted = "/deleted"

        // Config
        static let config = "/config"
    }
}

// MARK: - Config Response

struct AppConfigResponse: Codable {
    let pusherKey: String?
    let pusherCluster: String?

    enum CodingKeys: String, CodingKey {
        case pusherKey = "pusher_key"
        case pusherCluster = "pusher_cluster"
    }
}
