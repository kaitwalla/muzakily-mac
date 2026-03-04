import Foundation
import SwiftData

@Model
final class DownloadedSong {
    @Attribute(.unique) var songId: String
    var title: String
    var artistName: String
    var albumName: String
    var duration: Int
    var localPath: String
    var downloadedAt: Date
    var fileSize: Int64
    /// Original audio format from server
    var audioFormat: String?
    /// Transcoded format if downloaded in different format (nil if original)
    var transcodedFormat: String?
    /// Transcoded bitrate if downloaded in different format (nil if original)
    var transcodedBitrate: Int?

    init(
        songId: String,
        title: String,
        artistName: String,
        albumName: String,
        duration: Int,
        localPath: String,
        fileSize: Int64,
        audioFormat: String? = nil,
        transcodedFormat: String? = nil,
        transcodedBitrate: Int? = nil
    ) {
        self.songId = songId
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.localPath = localPath
        self.downloadedAt = Date()
        self.fileSize = fileSize
        self.audioFormat = audioFormat
        self.transcodedFormat = transcodedFormat
        self.transcodedBitrate = transcodedBitrate
    }

    var localURL: URL? {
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
}
