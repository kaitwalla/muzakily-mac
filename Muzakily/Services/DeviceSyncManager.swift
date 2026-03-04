import Foundation
import SwiftData
import Combine
import AppKit

struct SyncProgress {
    var phase: SyncPhase
    var currentFile: String?
    var processedCount: Int
    var totalCount: Int
    var bytesTransferred: Int64
    var totalBytes: Int64
    var skippedCount: Int  // Files that already exist and haven't changed

    var progress: Double {
        guard totalCount > 0 else { return 0 }
        return Double(processedCount) / Double(totalCount)
    }

    enum SyncPhase: String {
        case preparing = "Preparing..."
        case downloading = "Downloading songs..."
        case transcoding = "Transcoding..."
        case copying = "Copying files..."
        case generatingPlaylist = "Generating playlists..."
        case completed = "Completed"
        case failed = "Failed"
    }
}

/// Manifest stored on device to track synced files
struct SyncManifest: Codable {
    var version: Int = 1
    var lastSyncDate: Date
    var profileId: String
    var files: [SyncedFile]

    struct SyncedFile: Codable {
        let songId: String
        let filename: String
        let fileHash: String  // MD5 or file size + modified date for quick comparison
        let syncedAt: Date
    }
}

@MainActor
final class DeviceSyncManager: ObservableObject {
    static let shared = DeviceSyncManager()

    @Published var isSyncing = false
    @Published var progress = SyncProgress(
        phase: .preparing,
        currentFile: nil,
        processedCount: 0,
        totalCount: 0,
        bytesTransferred: 0,
        totalBytes: 0,
        skippedCount: 0
    )
    @Published var error: String?
    @Published var connectedVolumes: [URL] = []

    private var modelContext: ModelContext?
    private var volumeObservers: [Any] = []

    private init() {
        setupVolumeObserver()
        refreshConnectedVolumes()
    }

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Volume Detection

    private func setupVolumeObserver() {
        let mountObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                self?.refreshConnectedVolumes()
            }
        }
        volumeObservers.append(mountObserver)

        let unmountObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshConnectedVolumes()
            }
        }
        volumeObservers.append(unmountObserver)
    }

    func refreshConnectedVolumes() {
        let volumeURLs = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeIsRemovableKey, .volumeIsEjectableKey],
            options: [.skipHiddenVolumes]
        ) ?? []

        connectedVolumes = volumeURLs.filter { url in
            guard let values = try? url.resourceValues(forKeys: [.volumeIsRemovableKey, .volumeIsEjectableKey]) else {
                return false
            }
            return values.volumeIsRemovable == true || values.volumeIsEjectable == true
        }
    }

    // MARK: - Sync Profiles

    func getProfiles() -> [SyncProfile] {
        guard let context = modelContext else { return [] }

        let descriptor = FetchDescriptor<SyncProfile>(
            sortBy: [SortDescriptor(\.createdAt)]
        )

        do {
            return try context.fetch(descriptor)
        } catch {
            print("Failed to fetch sync profiles: \(error)")
            return []
        }
    }

    func createProfile(
        name: String,
        volumeURL: URL,
        syncContent: SyncContent,
        playlistIds: [String],
        musicDirectory: String,
        transcodeFormat: TranscodeFormat,
        generateM3U: Bool
    ) async throws {
        guard let context = modelContext else { return }

        let bookmark = try volumeURL.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )

        let profile = SyncProfile(
            name: name,
            volumePath: volumeURL.path,
            volumeBookmark: bookmark,
            syncContent: syncContent,
            playlistIds: playlistIds,
            musicDirectory: musicDirectory.isEmpty ? "Music" : musicDirectory,
            transcodeFormat: transcodeFormat,
            generateM3U: generateM3U
        )

        context.insert(profile)
        try context.save()
    }

    func deleteProfile(_ profile: SyncProfile) async throws {
        guard let context = modelContext else { return }
        context.delete(profile)
        try context.save()
    }

    // MARK: - Sync Operations

    func sync(profile: SyncProfile) async {
        guard !isSyncing else { return }
        guard let volumeURL = profile.volumeURL else {
            error = "Volume not available"
            return
        }

        // Start accessing security-scoped resource
        let didStartAccessing = volumeURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                volumeURL.stopAccessingSecurityScopedResource()
            }
        }

        isSyncing = true
        error = nil
        progress = SyncProgress(
            phase: .preparing,
            currentFile: nil,
            processedCount: 0,
            totalCount: 0,
            bytesTransferred: 0,
            totalBytes: 0,
            skippedCount: 0
        )

        do {
            // Get songs to sync (deduplicated) and playlist mappings
            let (songs, playlistSongMap) = try await getSongsForSync(profile: profile)
            progress.totalCount = songs.count

            // Create music folder on device (customizable directory name)
            let musicFolder = volumeURL.appendingPathComponent(profile.musicDirectory)
            if !FileManager.default.fileExists(atPath: musicFolder.path) {
                try FileManager.default.createDirectory(at: musicFolder, withIntermediateDirectories: true)
            }

            // Load existing manifest to check for unchanged files
            let manifestURL = musicFolder.appendingPathComponent(".muzakily-sync.json")
            let existingManifest = loadManifest(from: manifestURL)
            let existingFiles = Dictionary(
                uniqueKeysWithValues: (existingManifest?.files ?? []).map { ($0.songId, $0) }
            )

            // Maps song ID to synced file URL for M3U generation
            var songIdToFileURL: [String: URL] = [:]
            var newManifestFiles: [SyncManifest.SyncedFile] = []
            var tempFilesToCleanup: [URL] = []

            // Process each song (deduplicated - each song copied only once)
            for song in songs {
                progress.currentFile = song.title

                // Determine destination filename
                let filename = sanitizeFilename("\(song.displayArtist) - \(song.title)")
                let ext = profile.transcodeFormatType == .original ? (song.audioFormat ?? "mp3") : "m4a"
                let fullFilename = "\(filename).\(ext)"
                let destURL = musicFolder.appendingPathComponent(fullFilename)

                // Check if file already exists and matches
                if let existingFile = existingFiles[song.id],
                   existingFile.filename == fullFilename,
                   FileManager.default.fileExists(atPath: destURL.path) {
                    // File exists and matches - skip copying
                    songIdToFileURL[song.id] = destURL
                    newManifestFiles.append(existingFile)
                    progress.skippedCount += 1
                    progress.processedCount += 1
                    continue
                }

                progress.phase = .downloading

                // Get source file (downloaded, local, or download from server)
                let (sourceURL, isTemp) = try await getSourceFile(for: song)
                if isTemp {
                    tempFilesToCleanup.append(sourceURL)
                }

                // Transcode if needed
                if profile.transcodeFormatType != .original {
                    progress.phase = .transcoding
                    try await AudioTranscoder.shared.transcode(
                        inputURL: sourceURL,
                        outputURL: destURL,
                        format: profile.transcodeFormatType
                    )
                } else {
                    progress.phase = .copying
                    if FileManager.default.fileExists(atPath: destURL.path) {
                        try FileManager.default.removeItem(at: destURL)
                    }
                    try FileManager.default.copyItem(at: sourceURL, to: destURL)
                }

                // Create manifest entry for this file
                let fileHash = getFileHash(for: destURL)
                newManifestFiles.append(SyncManifest.SyncedFile(
                    songId: song.id,
                    filename: fullFilename,
                    fileHash: fileHash,
                    syncedAt: Date()
                ))

                songIdToFileURL[song.id] = destURL
                progress.processedCount += 1
            }

            // Cleanup temp files
            for tempFile in tempFilesToCleanup {
                try? FileManager.default.removeItem(at: tempFile)
            }

            // Generate M3U playlists (one per playlist, prefixed with !)
            if profile.generateM3U {
                progress.phase = .generatingPlaylist
                for (playlistName, songIds) in playlistSongMap {
                    let filesForPlaylist = songIds.compactMap { songIdToFileURL[$0] }
                    if !filesForPlaylist.isEmpty {
                        try generateM3UPlaylist(
                            name: "!\(playlistName)",
                            files: filesForPlaylist,
                            in: musicFolder
                        )
                    }
                }
            }

            // Save updated manifest
            let newManifest = SyncManifest(
                lastSyncDate: Date(),
                profileId: profile.id.uuidString,
                files: newManifestFiles
            )
            saveManifest(newManifest, to: manifestURL)

            // Update profile
            if let context = modelContext {
                profile.lastSyncAt = Date()
                profile.lastSyncSongCount = songs.count
                try context.save()
            }

            progress.phase = .completed

        } catch {
            self.error = error.localizedDescription
            progress.phase = .failed
        }

        isSyncing = false
    }

    // MARK: - Manifest Handling

    private func loadManifest(from url: URL) -> SyncManifest? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(SyncManifest.self, from: data) else {
            return nil
        }
        return manifest
    }

    private func saveManifest(_ manifest: SyncManifest, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(manifest) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func getFileHash(for url: URL) -> String {
        // Use file size + modification date as a quick hash
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64,
              let modDate = attrs[.modificationDate] as? Date else {
            return UUID().uuidString
        }
        return "\(size)-\(modDate.timeIntervalSince1970)"
    }

    /// Returns deduplicated songs and a mapping of playlist names to song IDs
    private func getSongsForSync(profile: SyncProfile) async throws -> ([Song], [String: [String]]) {
        var allSongs: [String: Song] = [:]  // Deduplicate by song ID
        var playlistSongMap: [String: [String]] = [:]  // Playlist name -> song IDs (preserves order)

        switch profile.syncContentType {
        case .favorites:
            let response: SongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.favorites
            )
            for song in response.data {
                allSongs[song.id] = song
            }
            playlistSongMap["Favorites"] = response.data.map { $0.id }

        case .playlist:
            // Fetch all selected playlists
            for playlistId in profile.playlistIds {
                // First get playlist details for the name
                let playlist: Playlist = try await APIClient.shared.request(
                    endpoint: APIConfig.Endpoints.playlist(playlistId)
                )

                // Fetch all songs from this playlist (paginated)
                var playlistSongIds: [String] = []
                var page = 1
                var hasMore = true

                while hasMore {
                    let response: SongResponse = try await APIClient.shared.request(
                        endpoint: APIConfig.Endpoints.playlistSongs(playlistId),
                        queryItems: [
                            URLQueryItem(name: "page", value: String(page)),
                            URLQueryItem(name: "per_page", value: "500")
                        ]
                    )
                    for song in response.data {
                        allSongs[song.id] = song  // Deduplicate
                        playlistSongIds.append(song.id)
                    }
                    hasMore = (response.meta?.currentPage ?? 1) < (response.meta?.lastPage ?? 1)
                    page += 1
                }

                playlistSongMap[playlist.name] = playlistSongIds
            }

        case .all:
            var page = 1
            var hasMore = true
            var allSongIds: [String] = []

            while hasMore {
                let response: SongResponse = try await APIClient.shared.request(
                    endpoint: APIConfig.Endpoints.songs,
                    queryItems: [
                        URLQueryItem(name: "page", value: String(page)),
                        URLQueryItem(name: "per_page", value: "100")
                    ]
                )
                for song in response.data {
                    allSongs[song.id] = song
                    allSongIds.append(song.id)
                }
                hasMore = (response.meta?.currentPage ?? 1) < (response.meta?.lastPage ?? 1)
                page += 1
            }

            playlistSongMap["All Songs"] = allSongIds
        }

        return (Array(allSongs.values), playlistSongMap)
    }

    /// Returns the source file URL and a flag indicating if it's a temporary file that should be cleaned up
    private func getSourceFile(for song: Song) async throws -> (URL, Bool) {
        // Check downloads first
        if let downloadedURL = DownloadManager.shared.getLocalPath(for: song.id) {
            return (downloadedURL, false)
        }

        // Check streaming cache
        if let cachedURL = StreamingCache.shared.getCachedPath(for: song.id) {
            return (cachedURL, false)
        }

        // Check local library
        if let localURL = LocalLibraryManager.shared.getLocalPath(for: song.id) {
            return (localURL, false)
        }

        // Download from server to temp
        let streamURL = try await APIClient.shared.getStreamURL(for: song.id)
        let ext: String
        switch song.audioFormat?.lowercased() {
        case "flac": ext = "flac"
        case "aac", "m4a": ext = "m4a"
        case "wav": ext = "wav"
        case "ogg": ext = "ogg"
        default: ext = "mp3"
        }
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(song.id)_\(UUID().uuidString)")
            .appendingPathExtension(ext)

        // Use download task to stream directly to disk (avoids loading entire file into memory)
        let (downloadedURL, _) = try await URLSession.shared.download(from: streamURL)
        try FileManager.default.moveItem(at: downloadedURL, to: tempURL)

        return (tempURL, true)
    }

    private func generateM3UPlaylist(name: String, files: [URL], in folder: URL) throws {
        var m3uContent = "#EXTM3U\n"

        for file in files {
            let relativePath = file.lastPathComponent
            m3uContent += "#EXTINF:-1,\(file.deletingPathExtension().lastPathComponent)\n"
            m3uContent += "\(relativePath)\n"
        }

        let playlistURL = folder.appendingPathComponent("\(name).m3u")
        try m3uContent.write(to: playlistURL, atomically: true, encoding: .utf8)
    }

    private func sanitizeFilename(_ name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: "/\\:*?\"<>|")
        return name.components(separatedBy: invalidChars).joined(separator: "_")
    }
}
