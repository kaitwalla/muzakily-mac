import Foundation
import SwiftData
import Combine

/// Priority levels for cache downloads
enum CachePriority: Int, Comparable {
    case prefetch = 0
    case nextInQueue = 1
    case currentlyPlaying = 2

    static func < (lhs: CachePriority, rhs: CachePriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A pending cache download task
private struct CacheTask: Identifiable {
    let id: String  // songId
    let song: Song
    let priority: CachePriority
    var task: Task<Void, Never>?
}

/// Manages streaming cache for songs that are played via streaming.
/// Caches songs in background while streaming, pre-fetches upcoming queue items,
/// and uses LRU eviction when cache hits size limit.
@MainActor
final class StreamingCache: ObservableObject {
    static let shared = StreamingCache()

    // MARK: - Constants

    private static let defaultCacheSizeMB: Int = 2048  // 2GB default
    private static let minCacheSizeMB: Int = 500       // 500MB minimum
    private static let maxCacheSizeMB: Int = 1048576   // 1TB maximum
    private static let maxConcurrentDownloads = 2
    private static let prefetchCount = 3              // Pre-fetch next 3 songs

    // MARK: - Published Properties

    @Published var currentCacheSize: Int64 = 0
    @Published var cachedSongCount: Int = 0
    @Published var isDownloading = false
    @Published var activeDownloads: Set<String> = []

    // MARK: - Settings

    private static let cacheSizeLimitKey = "streamingCacheSizeLimitMB"

    var cacheSizeLimitMB: Int {
        get {
            let saved = UserDefaults.standard.integer(forKey: Self.cacheSizeLimitKey)
            return saved > 0 ? saved : Self.defaultCacheSizeMB
        }
        set {
            let clamped = max(Self.minCacheSizeMB, min(Self.maxCacheSizeMB, newValue))
            UserDefaults.standard.set(clamped, forKey: Self.cacheSizeLimitKey)
            objectWillChange.send()
        }
    }

    var cacheSizeLimitBytes: Int64 {
        Int64(cacheSizeLimitMB) * 1024 * 1024
    }

    // MARK: - Private Properties

    private var modelContext: ModelContext?
    private var urlSession: URLSession
    private var pendingTasks: [String: CacheTask] = [:]
    private var activeTasks: [String: CacheTask] = [:]
    private var currentlyPlayingSongId: String?

    // MARK: - Cache Directory

    var cacheDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let cacheDir = appSupport.appendingPathComponent("Muzakily/StreamCache", isDirectory: true)

        if !FileManager.default.fileExists(atPath: cacheDir.path) {
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        }

        return cacheDir
    }

    // MARK: - Initialization

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300
        config.timeoutIntervalForResource = 3600
        self.urlSession = URLSession(configuration: config)
    }

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        refreshCacheStats()
    }

    // MARK: - Public API

    /// Check if a song is cached at the current quality settings (without updating LRU time)
    func isCached(songId: String) -> Bool {
        let settings = AudioQualitySettings.shared
        let cacheKey = CachedStreamingSong.cacheKey(
            songId: songId,
            format: settings.streamingFormat,
            bitrate: settings.streamingBitrate
        )
        return isCached(cacheKey: cacheKey)
    }

    /// Check if a specific cache key exists
    private func isCached(cacheKey: String) -> Bool {
        guard let context = modelContext else { return false }

        let descriptor = FetchDescriptor<CachedStreamingSong>(
            predicate: #Predicate { $0.cacheKey == cacheKey }
        )

        do {
            let count = try context.fetchCount(descriptor)
            return count > 0
        } catch {
            return false
        }
    }

    /// Get cached path for a song at current quality settings (updates LRU time if found)
    func getCachedPath(for songId: String) -> URL? {
        let settings = AudioQualitySettings.shared
        let cacheKey = CachedStreamingSong.cacheKey(
            songId: songId,
            format: settings.streamingFormat,
            bitrate: settings.streamingBitrate
        )
        return getCachedPath(forCacheKey: cacheKey)
    }

    /// Get cached path for a specific cache key
    private func getCachedPath(forCacheKey cacheKey: String) -> URL? {
        guard let context = modelContext else { return nil }

        var descriptor = FetchDescriptor<CachedStreamingSong>(
            predicate: #Predicate { $0.cacheKey == cacheKey }
        )
        descriptor.fetchLimit = 1

        do {
            let cached = try context.fetch(descriptor)
            if let entry = cached.first {
                let url = entry.localURL
                if FileManager.default.fileExists(atPath: url.path) {
                    // Update LRU time
                    entry.touch()
                    try context.save()
                    return url
                } else {
                    // File missing, remove stale entry
                    context.delete(entry)
                    try context.save()
                }
            }
        } catch {
            print("StreamingCache: Failed to get cached path: \(error)")
        }

        return nil
    }

    /// Cache the currently playing song (high priority)
    func cacheCurrentSong(_ song: Song) {
        // Don't cache if already cached or downloaded
        guard !isCached(songId: song.id),
              !DownloadManager.shared.isDownloaded(songId: song.id) else {
            return
        }

        currentlyPlayingSongId = song.id
        enqueue(song: song, priority: .currentlyPlaying)
    }

    /// Pre-fetch upcoming songs in queue
    func prefetchQueue(_ queue: [Song], currentIndex: Int) {
        // Pre-fetch next N songs after current
        let startIndex = currentIndex + 1
        let endIndex = min(startIndex + Self.prefetchCount, queue.count)

        guard startIndex < queue.count else { return }

        for i in startIndex..<endIndex {
            let song = queue[i]
            let priority: CachePriority = (i == startIndex) ? .nextInQueue : .prefetch

            // Skip if already cached or downloaded
            guard !isCached(songId: song.id),
                  !DownloadManager.shared.isDownloaded(songId: song.id),
                  pendingTasks[song.id] == nil,
                  activeTasks[song.id] == nil else {
                continue
            }

            enqueue(song: song, priority: priority)
        }
    }

    /// Clear all cached files
    func clearCache() async {
        // Cancel all pending and active downloads
        for (_, task) in pendingTasks {
            task.task?.cancel()
        }
        for (_, task) in activeTasks {
            task.task?.cancel()
        }
        pendingTasks.removeAll()
        activeTasks.removeAll()
        activeDownloads.removeAll()

        // Delete all files
        let fileManager = FileManager.default
        if let contents = try? fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: nil
        ) {
            for file in contents {
                try? fileManager.removeItem(at: file)
            }
        }

        // Clear database entries
        guard let context = modelContext else { return }

        let descriptor = FetchDescriptor<CachedStreamingSong>()
        do {
            let all = try context.fetch(descriptor)
            for entry in all {
                context.delete(entry)
            }
            try context.save()
        } catch {
            print("StreamingCache: Failed to clear cache database: \(error)")
        }

        refreshCacheStats()
    }

    /// Remove a cached song entry and return its file path (for moving to downloads)
    /// Returns the file URL if found and removed, nil otherwise
    func removeCachedEntry(for songId: String) -> URL? {
        guard let context = modelContext else { return nil }

        var descriptor = FetchDescriptor<CachedStreamingSong>(
            predicate: #Predicate { $0.songId == songId }
        )
        descriptor.fetchLimit = 1

        do {
            let cached = try context.fetch(descriptor)
            if let entry = cached.first {
                let url = entry.localURL
                if FileManager.default.fileExists(atPath: url.path) {
                    // Remove from database but keep file (caller will move it)
                    context.delete(entry)
                    try context.save()
                    refreshCacheStats()
                    return url
                } else {
                    // File missing, just remove stale entry
                    context.delete(entry)
                    try context.save()
                    refreshCacheStats()
                }
            }
        } catch {
            print("StreamingCache: Failed to remove cached entry: \(error)")
        }

        return nil
    }

    /// Refresh cache statistics
    func refreshCacheStats() {
        guard let context = modelContext else { return }

        let descriptor = FetchDescriptor<CachedStreamingSong>()
        do {
            let all = try context.fetch(descriptor)
            cachedSongCount = all.count
            currentCacheSize = all.reduce(0) { $0 + $1.fileSize }
        } catch {
            cachedSongCount = 0
            currentCacheSize = 0
        }
    }

    // MARK: - Private Methods

    private func enqueue(song: Song, priority: CachePriority) {
        // If already pending with lower priority, update priority
        if var existing = pendingTasks[song.id] {
            if priority > existing.priority {
                existing = CacheTask(id: song.id, song: song, priority: priority, task: existing.task)
                pendingTasks[song.id] = existing
            }
            return
        }

        // Add to pending
        pendingTasks[song.id] = CacheTask(id: song.id, song: song, priority: priority)
        processQueue()
    }

    private func processQueue() {
        // Start downloads up to max concurrent limit
        while activeTasks.count < Self.maxConcurrentDownloads && !pendingTasks.isEmpty {
            // Find highest priority pending task
            guard let (songId, task) = pendingTasks.max(by: { $0.value.priority < $1.value.priority }) else {
                break
            }

            pendingTasks.removeValue(forKey: songId)

            var mutableTask = task
            mutableTask.task = Task { [weak self] in
                await self?.downloadSong(task.song)
            }

            activeTasks[songId] = mutableTask
            activeDownloads.insert(songId)
            isDownloading = true
        }
    }

    private func downloadSong(_ song: Song) async {
        defer {
            activeTasks.removeValue(forKey: song.id)
            activeDownloads.remove(song.id)
            isDownloading = !activeTasks.isEmpty
            processQueue()
        }

        let settings = AudioQualitySettings.shared
        let format = settings.streamingFormat
        let bitrate = settings.streamingBitrate

        do {
            try Task.checkCancellation()

            // Ensure space before downloading
            await ensureCacheSpace(neededBytes: estimatedFileSize(for: song))

            // Get stream URL with quality settings
            let streamURL = try await APIClient.shared.getStreamURL(
                for: song.id,
                format: format,
                bitrate: bitrate
            )

            var request = URLRequest(url: streamURL)
            if let token = KeychainHelper.shared.getToken() {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }

            try Task.checkCancellation()

            // Download file
            let (tempURL, response) = try await urlSession.download(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return
            }

            try Task.checkCancellation()

            // Determine file extension based on format
            let ext: String
            if format != .original {
                ext = format.fileExtension
            } else {
                ext = fileExtension(for: song.audioFormat)
            }

            // Build cache key and filename
            let cacheKey = CachedStreamingSong.cacheKey(songId: song.id, format: format, bitrate: bitrate)
            let filename = "\(cacheKey).\(ext)"
            let destinationURL = cacheDirectory.appendingPathComponent(filename)

            // Remove existing if any
            try? FileManager.default.removeItem(at: destinationURL)

            // Move to cache directory
            try FileManager.default.moveItem(at: tempURL, to: destinationURL)

            // Get file size
            let attributes = try FileManager.default.attributesOfItem(atPath: destinationURL.path)
            let fileSize = attributes[.size] as? Int64 ?? 0

            // Save to database
            guard let context = modelContext else { return }

            let cached = CachedStreamingSong(
                songId: song.id,
                title: song.title,
                artistName: song.displayArtist,
                albumName: song.displayAlbum,
                duration: Int(song.length),
                localPath: destinationURL.path,
                fileSize: fileSize,
                audioFormat: song.audioFormat ?? "mp3",
                transcodedFormat: format != .original ? format.rawValue : nil,
                transcodedBitrate: format != .original ? bitrate.rawValue : nil
            )
            context.insert(cached)
            try context.save()

            refreshCacheStats()

        } catch is CancellationError {
            // Download was cancelled
        } catch {
            print("StreamingCache: Failed to cache song \(song.id): \(error)")
        }
    }

    private func estimatedFileSize(for song: Song) -> Int64 {
        // Estimate ~1MB per minute for compressed audio
        let minutes = song.length / 60.0
        return Int64(minutes * 1024 * 1024)
    }

    private func fileExtension(for audioFormat: String?) -> String {
        switch audioFormat?.lowercased() {
        case "flac": return "flac"
        case "aac", "m4a": return "m4a"
        case "wav": return "wav"
        case "ogg": return "ogg"
        default: return "mp3"
        }
    }

    /// Ensure cache has enough space by evicting LRU entries
    private func ensureCacheSpace(neededBytes: Int64) async {
        guard let context = modelContext else { return }

        // Calculate space needed
        let targetSize = cacheSizeLimitBytes - neededBytes
        var currentSize = currentCacheSize

        guard currentSize > targetSize else { return }

        // Fetch all cached songs sorted by LRU (oldest access first)
        let descriptor = FetchDescriptor<CachedStreamingSong>(
            sortBy: [SortDescriptor(\.lastAccessedAt, order: .forward)]
        )

        do {
            let cached = try context.fetch(descriptor)

            for entry in cached {
                // Don't evict currently playing song
                if entry.songId == currentlyPlayingSongId {
                    continue
                }

                // Don't evict songs currently being played from cache
                if PlayerManager.shared.currentSong?.id == entry.songId {
                    continue
                }

                // Delete file
                try? FileManager.default.removeItem(atPath: entry.localPath)

                // Delete database entry
                context.delete(entry)
                currentSize -= entry.fileSize

                if currentSize <= targetSize {
                    break
                }
            }

            try context.save()
            refreshCacheStats()

        } catch {
            print("StreamingCache: Failed to evict cache: \(error)")
        }
    }
}
