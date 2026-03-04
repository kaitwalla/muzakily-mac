import Foundation
import SwiftData

/// SwiftData model for tracking songs cached during streaming.
/// These are temporary cached files that use LRU eviction, separate from permanent downloads.
@Model
final class CachedStreamingSong {
    /// Unique cache key: songId + quality suffix (e.g., "uuid_mp3_256" or just "uuid" for original)
    @Attribute(.unique) var cacheKey: String
    var songId: String
    var title: String
    var artistName: String
    var albumName: String
    var duration: Int
    var localPath: String
    var fileSize: Int64
    var audioFormat: String
    /// Transcoded format (nil if original)
    var transcodedFormat: String?
    /// Transcoded bitrate (nil if original)
    var transcodedBitrate: Int?
    var cachedAt: Date
    var lastAccessedAt: Date

    init(
        songId: String,
        title: String,
        artistName: String,
        albumName: String,
        duration: Int,
        localPath: String,
        fileSize: Int64,
        audioFormat: String,
        transcodedFormat: String? = nil,
        transcodedBitrate: Int? = nil
    ) {
        // Build cache key from song ID and quality
        if let format = transcodedFormat, let bitrate = transcodedBitrate {
            self.cacheKey = "\(songId)_\(format)_\(bitrate)"
        } else {
            self.cacheKey = songId
        }
        self.songId = songId
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.localPath = localPath
        self.fileSize = fileSize
        self.audioFormat = audioFormat
        self.transcodedFormat = transcodedFormat
        self.transcodedBitrate = transcodedBitrate
        self.cachedAt = Date()
        self.lastAccessedAt = Date()
    }

    /// Generate cache key for lookup
    static func cacheKey(songId: String, format: AudioFormat?, bitrate: AudioBitrate?) -> String {
        if let format = format, format != .original, let bitrate = bitrate {
            return "\(songId)_\(format.rawValue)_\(bitrate.rawValue)"
        }
        return songId
    }

    var localURL: URL {
        URL(fileURLWithPath: localPath)
    }

    var formattedDuration: String {
        let minutes = duration / 60
        let seconds = duration % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    /// Update last accessed time (for LRU tracking)
    func touch() {
        lastAccessedAt = Date()
    }
}
