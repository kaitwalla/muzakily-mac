import Foundation
import SwiftData

@Model
final class LocalSong {
    @Attribute(.unique) var filePath: String
    var title: String
    var artistName: String?
    var albumName: String?
    var duration: Int
    var matchedSongId: String?
    var fileSize: Int64
    var lastModified: Date
    var addedAt: Date

    init(filePath: String, title: String, artistName: String? = nil, albumName: String? = nil, duration: Int, matchedSongId: String? = nil, fileSize: Int64, lastModified: Date) {
        self.filePath = filePath
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.matchedSongId = matchedSongId
        self.fileSize = fileSize
        self.lastModified = lastModified
        self.addedAt = Date()
    }

    var localURL: URL {
        URL(fileURLWithPath: filePath)
    }

    var formattedDuration: String {
        let minutes = duration / 60
        let seconds = duration % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var displayArtist: String {
        artistName ?? "Unknown Artist"
    }

    var displayAlbum: String {
        albumName ?? "Unknown Album"
    }
}

@Model
final class LocalLibraryFolder {
    @Attribute(.unique) var path: String
    var bookmark: Data?
    var addedAt: Date
    var lastScanAt: Date?
    var songCount: Int

    init(path: String, bookmark: Data? = nil) {
        self.path = path
        self.bookmark = bookmark
        self.addedAt = Date()
        self.lastScanAt = nil
        self.songCount = 0
    }

    var url: URL? {
        if let bookmark = bookmark {
            var isStale = false
            // Note: Don't use .withSecurityScope for non-sandboxed apps
            if let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) {
                if isStale {
                    // Refresh the stale bookmark while we still have a valid URL
                    if let newBookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                        self.bookmark = newBookmark
                    }
                }
                return url
            }
        }
        // Fall back to path - works for non-sandboxed apps
        return URL(fileURLWithPath: path)
    }
}
