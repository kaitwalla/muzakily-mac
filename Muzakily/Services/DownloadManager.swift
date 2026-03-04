import Foundation
import SwiftData
import Combine

enum DownloadState: Equatable {
    case idle
    case downloading(progress: Double)
    case completed
    case failed(error: String)
}

struct DownloadTask: Identifiable {
    let id: String  // Song ID (UUID)
    let song: Song
    var state: DownloadState = .idle
    var progress: Double = 0
}

@MainActor
final class DownloadManager: ObservableObject {
    static let shared = DownloadManager()

    @Published var activeDownloads: [String: DownloadTask] = [:]
    @Published var downloadQueue: [DownloadTask] = []

    private var urlSession: URLSession
    private var modelContext: ModelContext?
    private var downloadTasks: [String: Task<Void, Never>] = [:]

    private init() {
        // Use default configuration for async/await compatibility
        // Background URLSession requires delegate-based callbacks, not async/await
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300
        config.timeoutIntervalForResource = 3600 // 1 hour for large files
        self.urlSession = URLSession(configuration: config)
    }

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Downloads Directory

    var downloadsDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let downloads = appSupport.appendingPathComponent("Muzakily/Downloads", isDirectory: true)

        if !FileManager.default.fileExists(atPath: downloads.path) {
            try? FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        }

        return downloads
    }

    // MARK: - Download Operations

    func download(song: Song) async {
        guard activeDownloads[song.id] == nil else { return }

        let downloadTask = DownloadTask(id: song.id, song: song, state: .downloading(progress: 0))
        activeDownloads[song.id] = downloadTask

        let songId = song.id
        let settings = AudioQualitySettings.shared
        let downloadFormat = settings.downloadFormat
        let downloadBitrate = settings.downloadBitrate

        let task = Task { @MainActor [weak self] in
            guard let self = self else { return }

            do {
                // Check for cancellation
                try Task.checkCancellation()

                // Determine file extension based on download format setting
                let ext: String
                if downloadFormat != .original {
                    ext = downloadFormat.fileExtension
                } else {
                    switch song.audioFormat?.lowercased() {
                    case "flac": ext = "flac"
                    case "aac", "m4a": ext = "m4a"
                    case "wav": ext = "wav"
                    case "ogg": ext = "ogg"
                    default: ext = "mp3"
                    }
                }
                let filename = "\(song.id).\(ext)"
                let destinationURL = self.downloadsDirectory.appendingPathComponent(filename)

                // Check if song is already in streaming cache - move instead of re-download
                if let cachedURL = StreamingCache.shared.removeCachedEntry(for: song.id) {
                    // Remove existing file if any
                    try? FileManager.default.removeItem(at: destinationURL)

                    // Move from cache to downloads
                    try FileManager.default.moveItem(at: cachedURL, to: destinationURL)

                    // Get file size
                    let attributes = try FileManager.default.attributesOfItem(atPath: destinationURL.path)
                    let fileSize = attributes[.size] as? Int64 ?? 0

                    // Save to SwiftData (note: cache may have different quality than download settings)
                    if let context = self.modelContext {
                        let downloaded = DownloadedSong(
                            songId: song.id,
                            title: song.title,
                            artistName: song.displayArtist,
                            albumName: song.displayAlbum,
                            duration: Int(song.length),
                            localPath: destinationURL.path,
                            fileSize: fileSize,
                            audioFormat: song.audioFormat,
                            transcodedFormat: downloadFormat != .original ? downloadFormat.rawValue : nil,
                            transcodedBitrate: downloadFormat != .original ? downloadBitrate.rawValue : nil
                        )
                        context.insert(downloaded)
                        try context.save()
                    }

                    self.activeDownloads[song.id]?.state = .completed

                    // Remove from active after delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                        self?.activeDownloads.removeValue(forKey: song.id)
                        self?.downloadTasks.removeValue(forKey: songId)
                    }
                    return
                }

                // Not in cache, download from server with quality settings
                let streamURL = try await APIClient.shared.getStreamURL(
                    for: song.id,
                    format: downloadFormat,
                    bitrate: downloadBitrate
                )

                // Create download request
                var request = URLRequest(url: streamURL)
                if let token = KeychainHelper.shared.getToken() {
                    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                }

                // Check for cancellation before starting download
                try Task.checkCancellation()

                // Start download
                let (tempURL, response) = try await self.urlSession.download(for: request)

                guard let httpResponse = response as? HTTPURLResponse,
                      httpResponse.statusCode == 200 else {
                    throw NetworkError.serverError((response as? HTTPURLResponse)?.statusCode ?? 0, "Download failed")
                }

                // Check for cancellation after download
                try Task.checkCancellation()

                // Remove existing file if any
                try? FileManager.default.removeItem(at: destinationURL)

                // Move to final location
                try FileManager.default.moveItem(at: tempURL, to: destinationURL)

                // Get file size
                let attributes = try FileManager.default.attributesOfItem(atPath: destinationURL.path)
                let fileSize = attributes[.size] as? Int64 ?? 0

                // Save to SwiftData
                if let context = self.modelContext {
                    let downloaded = DownloadedSong(
                        songId: song.id,
                        title: song.title,
                        artistName: song.displayArtist,
                        albumName: song.displayAlbum,
                        duration: Int(song.length),
                        localPath: destinationURL.path,
                        fileSize: fileSize,
                        audioFormat: song.audioFormat,
                        transcodedFormat: downloadFormat != .original ? downloadFormat.rawValue : nil,
                        transcodedBitrate: downloadFormat != .original ? downloadBitrate.rawValue : nil
                    )
                    context.insert(downloaded)
                    try context.save()
                }

                self.activeDownloads[song.id]?.state = .completed

                // Remove from active after delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.activeDownloads.removeValue(forKey: song.id)
                    self?.downloadTasks.removeValue(forKey: songId)
                }

            } catch is CancellationError {
                // Task was cancelled, clean up
                self.activeDownloads.removeValue(forKey: songId)
            } catch {
                self.activeDownloads[song.id]?.state = .failed(error: error.localizedDescription)

                // Remove from active after delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                    self?.activeDownloads.removeValue(forKey: song.id)
                    self?.downloadTasks.removeValue(forKey: songId)
                }
            }
        }

        downloadTasks[songId] = task
    }

    func cancelDownload(songId: String) {
        downloadTasks[songId]?.cancel()
        downloadTasks.removeValue(forKey: songId)
        activeDownloads.removeValue(forKey: songId)
    }

    func deleteDownload(songId: String) async {
        guard let context = modelContext else { return }

        // Use predicate for efficient query
        let descriptor = FetchDescriptor<DownloadedSong>(
            predicate: #Predicate { $0.songId == songId }
        )

        do {
            let downloads = try context.fetch(descriptor)
            for download in downloads {
                // Delete file
                try? FileManager.default.removeItem(atPath: download.localPath)
                // Delete from database
                context.delete(download)
            }
            try context.save()
        } catch {
            print("Failed to delete download: \(error)")
        }
    }

    // MARK: - Query

    func isDownloaded(songId: String) -> Bool {
        guard let context = modelContext else { return false }

        // Use predicate and fetchCount for efficiency
        let descriptor = FetchDescriptor<DownloadedSong>(
            predicate: #Predicate { $0.songId == songId }
        )

        do {
            let count = try context.fetchCount(descriptor)
            return count > 0
        } catch {
            return false
        }
    }

    func getLocalPath(for songId: String) -> URL? {
        guard let context = modelContext else { return nil }

        // Use predicate with limit for efficiency
        var descriptor = FetchDescriptor<DownloadedSong>(
            predicate: #Predicate { $0.songId == songId }
        )
        descriptor.fetchLimit = 1

        do {
            let downloads = try context.fetch(descriptor)
            if let download = downloads.first {
                let url = URL(fileURLWithPath: download.localPath)
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
        } catch {
            print("Failed to get local path: \(error)")
        }

        return nil
    }

    func fetchAllDownloads() -> [DownloadedSong] {
        guard let context = modelContext else { return [] }

        let descriptor = FetchDescriptor<DownloadedSong>(
            sortBy: [SortDescriptor(\.downloadedAt, order: .reverse)]
        )

        do {
            return try context.fetch(descriptor)
        } catch {
            print("Failed to fetch downloads: \(error)")
            return []
        }
    }
}
