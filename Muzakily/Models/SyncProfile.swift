import Foundation
import SwiftData

enum TranscodeFormat: String, Codable, CaseIterable {
    case original = "original"
    case mp3320 = "mp3_320"
    case mp3256 = "mp3_256"
    case mp3192 = "mp3_192"

    var displayName: String {
        switch self {
        case .original: return "Original Format"
        case .mp3320: return "MP3 320kbps"
        case .mp3256: return "MP3 256kbps"
        case .mp3192: return "MP3 192kbps"
        }
    }

    var bitrate: Int? {
        switch self {
        case .original: return nil
        case .mp3320: return 320
        case .mp3256: return 256
        case .mp3192: return 192
        }
    }
}

enum SyncContent: String, Codable, CaseIterable {
    case favorites = "favorites"
    case playlist = "playlist"
    case all = "all"

    var displayName: String {
        switch self {
        case .favorites: return "Favorites"
        case .playlist: return "Playlists"
        case .all: return "All Songs"
        }
    }
}

@Model
final class SyncProfile {
    @Attribute(.unique) var id: UUID
    var name: String
    var volumePath: String
    var volumeBookmark: Data?
    var syncContent: String  // SyncContent raw value
    var playlistIdsJSON: String  // JSON array of playlist IDs
    var musicDirectory: String  // Customizable target directory name
    var transcodeFormat: String  // TranscodeFormat raw value
    var generateM3U: Bool
    var createdAt: Date
    var lastSyncAt: Date?
    var lastSyncSongCount: Int

    init(name: String, volumePath: String, volumeBookmark: Data? = nil, syncContent: SyncContent = .favorites, playlistIds: [String] = [], musicDirectory: String = "Music", transcodeFormat: TranscodeFormat = .original, generateM3U: Bool = true) {
        self.id = UUID()
        self.name = name
        self.volumePath = volumePath
        self.volumeBookmark = volumeBookmark
        self.syncContent = syncContent.rawValue
        self.playlistIdsJSON = (try? JSONEncoder().encode(playlistIds).base64EncodedString()) ?? "[]"
        self.musicDirectory = musicDirectory
        self.transcodeFormat = transcodeFormat.rawValue
        self.generateM3U = generateM3U
        self.createdAt = Date()
        self.lastSyncAt = nil
        self.lastSyncSongCount = 0
    }

    var playlistIds: [String] {
        get {
            guard let data = Data(base64Encoded: playlistIdsJSON),
                  let ids = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return ids
        }
        set {
            playlistIdsJSON = (try? JSONEncoder().encode(newValue).base64EncodedString()) ?? "[]"
        }
    }

    var syncContentType: SyncContent {
        SyncContent(rawValue: syncContent) ?? .favorites
    }

    var transcodeFormatType: TranscodeFormat {
        TranscodeFormat(rawValue: transcodeFormat) ?? .original
    }

    var volumeURL: URL? {
        if let bookmark = volumeBookmark {
            var isStale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale) {
                if isStale {
                    // Bookmark is stale but still resolved - we should refresh it
                    // For now, just log and return the URL
                    print("Warning: Volume bookmark is stale for \(name)")
                }
                return url
            }
        }
        return URL(fileURLWithPath: volumePath)
    }
}
