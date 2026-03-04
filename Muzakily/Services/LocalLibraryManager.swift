import Foundation
import SwiftData
import AVFoundation
import Combine

@MainActor
final class LocalLibraryManager: ObservableObject {
    static let shared = LocalLibraryManager()

    @Published var isScanning = false
    @Published var scanProgress: Double = 0
    @Published var scannedCount = 0
    @Published var matchedCount = 0
    @Published var error: String?
    private var shouldCancelScan = false

    enum MatchingMode: String, CaseIterable {
        case filenameOnly = "Filename Only (Fast)"
        case metadata = "File Metadata (Slow)"
    }

    @Published var matchingMode: MatchingMode = .filenameOnly

    func cancelScan() {
        shouldCancelScan = true
    }

    private var modelContext: ModelContext?
    private var fileWatchers: [DispatchSourceFileSystemObject] = []

    private let supportedExtensions = ["mp3", "m4a", "flac", "wav", "aac", "ogg", "opus", "wma", "alac"]

    private init() {}

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Folder Management

    func addFolder(url: URL) async throws {
        guard let context = modelContext else {
            throw NSError(domain: "LocalLibraryManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Database not initialized"])
        }

        // Verify folder is accessible
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw NSError(domain: "LocalLibraryManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Path is not a valid folder"])
        }

        // Create bookmark for persistent access
        let bookmark: Data
        do {
            bookmark = try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            print("Bookmark creation failed: \(error)")
            throw NSError(domain: "LocalLibraryManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Could not create bookmark: \(error.localizedDescription)"])
        }

        let folder = LocalLibraryFolder(path: url.path, bookmark: bookmark)
        context.insert(folder)

        do {
            try context.save()
            print("Folder saved successfully: \(url.path)")
        } catch {
            print("Failed to save folder: \(error)")
            throw error
        }

        // Verify it was saved
        let savedFolders = getFolders()
        print("Folders after save: \(savedFolders.count) - paths: \(savedFolders.map { $0.path })")

        // Scan the folder
        await scanFolder(folder)
    }

    func removeFolder(path: String) async throws {
        guard let context = modelContext else { return }

        // Delete folder entry
        // Note: SwiftData predicates have limited variable capture support, so fetch all and filter
        let folderDescriptor = FetchDescriptor<LocalLibraryFolder>()
        let allFolders = try context.fetch(folderDescriptor)
        let foldersToDelete = allFolders.filter { $0.path == path }
        for folder in foldersToDelete {
            context.delete(folder)
        }

        // Delete songs from this folder
        // Note: hasPrefix isn't supported in SwiftData predicates, so we fetch all and filter
        let songDescriptor = FetchDescriptor<LocalSong>()
        let allSongs = try context.fetch(songDescriptor)
        let songsToDelete = allSongs.filter { $0.filePath.hasPrefix(path) }
        for song in songsToDelete {
            context.delete(song)
        }

        try context.save()
    }

    func getFolders() -> [LocalLibraryFolder] {
        guard let context = modelContext else { return [] }

        let descriptor = FetchDescriptor<LocalLibraryFolder>(
            sortBy: [SortDescriptor(\.addedAt)]
        )

        do {
            return try context.fetch(descriptor)
        } catch {
            print("Failed to fetch folders: \(error)")
            return []
        }
    }

    // MARK: - Scanning

    func scanAllFolders() async {
        guard !isScanning else { return }
        isScanning = true
        scannedCount = 0
        matchedCount = 0
        scanProgress = 0
        shouldCancelScan = false
        existingFilePaths.removeAll()

        let folders = getFolders()
        for (index, folder) in folders.enumerated() {
            if shouldCancelScan { break }
            await scanFolder(folder)
            scanProgress = Double(index + 1) / Double(folders.count)
        }

        shouldCancelScan = false
        isScanning = false

        // Log unmatched samples for debugging
        if !unmatchedFiles.isEmpty {
            print("Sample unmatched files (\(unmatchedFiles.count) shown):")
            for file in unmatchedFiles.prefix(20) {
                print("  - \(file)")
            }
        }
    }

    // Cache of existing file paths to avoid repeated DB queries
    private var existingFilePaths: Set<String> = []
    // Current folder being scanned (for computing relative paths)
    private var currentScanBasePath: String = ""

    func scanFolder(_ folder: LocalLibraryFolder) async {
        guard let url = folder.url, let context = modelContext else { return }

        // Check folder still exists (might have been removed)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            print("Folder no longer exists: \(url.path)")
            return
        }

        // Store base path for computing relative paths during matching
        currentScanBasePath = url.path

        // Pre-load existing file paths once
        if existingFilePaths.isEmpty {
            let descriptor = FetchDescriptor<LocalSong>()
            if let existing = try? context.fetch(descriptor) {
                existingFilePaths = Set(existing.map { $0.filePath })
                print("Loaded \(existingFilePaths.count) existing file paths")
            }
        }

        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            print("Could not enumerate folder: \(url.path)")
            return
        }

        var folderSongCount = 0
        var folderMatchedCount = 0

        while let fileURL = enumerator.nextObject() as? URL {
            // Check for cancellation
            if shouldCancelScan { break }

            guard supportedExtensions.contains(fileURL.pathExtension.lowercased()) else {
                continue
            }

            let wasMatched = await processAudioFile(fileURL)
            folderSongCount += 1
            scannedCount += 1
            if wasMatched {
                folderMatchedCount += 1
                matchedCount += 1
            }

            // Batch save every 100 files
            if folderSongCount % 100 == 0 {
                try? context.save()
            }
        }

        // Final save and update folder info
        let folderPath = folder.path
        let descriptor = FetchDescriptor<LocalLibraryFolder>()
        do {
            let allFolders = try context.fetch(descriptor)
            if let updateFolder = allFolders.first(where: { $0.path == folderPath }) {
                updateFolder.lastScanAt = Date()
                updateFolder.songCount = folderSongCount
                print("Updated folder \(folderPath): \(folderSongCount) songs, \(folderMatchedCount) matched")
            }
            try context.save()
        } catch {
            self.error = "Failed to save: \(error.localizedDescription)"
            print("Save error: \(error)")
        }
    }

    /// Process an audio file and return whether it matched a server song
    @discardableResult
    private func processAudioFile(_ url: URL) async -> Bool {
        guard let context = modelContext else { return false }

        let filePath = url.path

        // Check cache first (fast) - already processed
        if existingFilePaths.contains(filePath) {
            return false
        }

        let filename = url.deletingPathExtension().lastPathComponent

        // Compute relative path from scan base (for storage_path matching)
        var relativePath: String? = nil
        if !currentScanBasePath.isEmpty && filePath.hasPrefix(currentScanBasePath) {
            relativePath = String(filePath.dropFirst(currentScanBasePath.count + 1))  // +1 for slash
        }

        var title = filename
        var artist: String?
        var album: String?
        var durationSeconds = 0

        // Only extract metadata if mode requires it
        if matchingMode == .metadata {
            let asset = AVURLAsset(url: url)
            if let metadata = try? await asset.load(.commonMetadata) {
                for item in metadata {
                    if let commonKey = item.commonKey {
                        switch commonKey {
                        case .commonKeyTitle:
                            if let value = try? await item.load(.stringValue) {
                                title = value
                            }
                        case .commonKeyArtist:
                            artist = try? await item.load(.stringValue)
                        case .commonKeyAlbumName:
                            album = try? await item.load(.stringValue)
                        default:
                            break
                        }
                    }
                }
            }
            if let duration = try? await asset.load(.duration) {
                durationSeconds = Int(CMTimeGetSeconds(duration))
            }
        }

        // Match against cached library (using storage_path if available)
        let matchedId = matchWithCachedSongs(filename: filename, title: title, artist: artist, relativePath: relativePath)

        // Get basic file attributes
        let attributes = try? FileManager.default.attributesOfItem(atPath: filePath)
        let fileSize = attributes?[.size] as? Int64 ?? 0
        let lastModified = attributes?[.modificationDate] as? Date ?? Date()

        let localSong = LocalSong(
            filePath: filePath,
            title: title,
            artistName: artist,
            albumName: album,
            duration: durationSeconds,
            matchedSongId: matchedId,
            fileSize: fileSize,
            lastModified: lastModified
        )

        context.insert(localSong)
        existingFilePaths.insert(filePath)

        return matchedId != nil
    }

    // Song lookup built from cached library - set before scanning
    private var songLookup: [String: String] = [:]  // normalized key -> song ID
    private var unmatchedFiles: [String] = []  // For debugging

    // Storage path lookup (for R2 mirrors) - maps relative path to song ID
    private var storagePathLookup: [String: String] = [:]

    /// Build lookup dictionary from cached library songs
    func prepareSongLookup(from songs: [Song]) {
        songLookup.removeAll()
        storagePathLookup.removeAll()
        unmatchedFiles.removeAll()

        for song in songs {
            // PRIMARY: Index by storage_path (for exact R2 mirrors)
            if let storagePath = song.storagePath {
                // Store full path
                storagePathLookup[storagePath] = song.id
                // Also store just the filename without extension
                let filename = URL(fileURLWithPath: storagePath).deletingPathExtension().lastPathComponent
                storagePathLookup[filename] = song.id
            }

            // FALLBACK: Index by title for non-exact matches
            let normalizedTitle = normalizeForMatching(song.title)
            if songLookup[normalizedTitle] == nil {
                songLookup[normalizedTitle] = song.id
            }

            // Index by "artist - title"
            if let artist = song.artistName {
                let artistTitle = normalizeForMatching("\(artist) \(song.title)")
                if songLookup[artistTitle] == nil {
                    songLookup[artistTitle] = song.id
                }
            }
        }
        print("Built storage path lookup with \(storagePathLookup.count) entries, title lookup with \(songLookup.count) entries from \(songs.count) songs")
    }

    private func normalizeForMatching(_ string: String) -> String {
        string.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
    }

    /// Parse filename to extract potential song title, stripping track numbers etc.
    private func parseFilename(_ filename: String) -> (title: String, artist: String?) {
        var cleaned = filename

        // Remove leading track numbers: "01 - ", "01. ", "1 - ", "01 ", etc.
        cleaned = cleaned.replacingOccurrences(
            of: "^\\d{1,3}[\\s._-]+",
            with: "",
            options: .regularExpression
        )

        // Check for "Artist - Title" format
        if let dashRange = cleaned.range(of: " - ") {
            let artist = String(cleaned[..<dashRange.lowerBound])
            let title = String(cleaned[dashRange.upperBound...])
            return (title, artist)
        }

        return (cleaned, nil)
    }

    private func matchWithCachedSongs(filename: String, title: String, artist: String?, relativePath: String?) -> String? {
        // 1. Exact relative path match
        if let path = relativePath, let id = storagePathLookup[path] {
            return id
        }

        // 2. Try relative path with different base folders stripped
        // e.g., "music/Artist/Album/song.mp3" might match "Artist/Album/song.mp3"
        if let path = relativePath {
            // Try stripping first component(s)
            var components = path.components(separatedBy: "/")
            while components.count > 1 {
                components.removeFirst()
                let subPath = components.joined(separator: "/")
                if let id = storagePathLookup[subPath] {
                    return id
                }
            }
        }

        // 3. Match by filename only (storage_path filename without extension)
        if let id = storagePathLookup[filename] {
            return id
        }

        // 4. Fallback: title-based matching
        let normalizedFilename = normalizeForMatching(filename)
        if let id = songLookup[normalizedFilename] {
            return id
        }

        // Parse filename for better matching
        let parsed = parseFilename(filename)
        let normalizedParsedTitle = normalizeForMatching(parsed.title)
        if let id = songLookup[normalizedParsedTitle] {
            return id
        }

        // Try artist + title
        if let parsedArtist = parsed.artist {
            let artistTitle = normalizeForMatching("\(parsedArtist) \(parsed.title)")
            if let id = songLookup[artistTitle] {
                return id
            }
        }

        // Log unmatched for debugging
        if unmatchedFiles.count < 20 {
            unmatchedFiles.append("\(relativePath ?? filename)")
        }

        return nil
    }

    /// Get list of unmatched files for debugging
    func getUnmatchedSamples() -> [String] {
        return unmatchedFiles
    }

    // MARK: - Query

    func getLocalPath(for songId: String) -> URL? {
        guard let context = modelContext else { return nil }

        let descriptor = FetchDescriptor<LocalSong>()

        do {
            let allSongs = try context.fetch(descriptor)
            if let song = allSongs.first(where: { $0.matchedSongId == songId }) {
                let url = URL(fileURLWithPath: song.filePath)
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
        } catch {
            print("Failed to get local path: \(error)")
        }

        return nil
    }

    func getAllLocalSongs() -> [LocalSong] {
        guard let context = modelContext else { return [] }

        let descriptor = FetchDescriptor<LocalSong>(
            sortBy: [SortDescriptor(\.title)]
        )

        do {
            return try context.fetch(descriptor)
        } catch {
            print("Failed to fetch local songs: \(error)")
            return []
        }
    }

    func getMatchedLocalSongsCount() -> Int {
        guard let context = modelContext else { return 0 }

        let descriptor = FetchDescriptor<LocalSong>()

        do {
            let allSongs = try context.fetch(descriptor)
            return allSongs.filter { $0.matchedSongId != nil }.count
        } catch {
            return 0
        }
    }

    /// Clear all matched song IDs from local songs
    /// Called when the library cache is cleared to prevent stale matches
    func clearAllMatchedSongIds() {
        print("[LocalLibraryManager] clearAllMatchedSongIds called")

        guard let context = modelContext else {
            print("[LocalLibraryManager] ERROR: No model context set!")
            ErrorLogManager.shared.log("Cannot clear matched songs - no database context", source: "LocalLibrary")
            return
        }

        let descriptor = FetchDescriptor<LocalSong>()

        do {
            let allSongs = try context.fetch(descriptor)
            let matchedBefore = allSongs.filter { $0.matchedSongId != nil }.count
            print("[LocalLibraryManager] Found \(allSongs.count) local songs, \(matchedBefore) with matches")

            for song in allSongs {
                song.matchedSongId = nil
            }
            try context.save()

            // Also clear the in-memory cache
            existingFilePaths.removeAll()
            matchedCount = 0

            let matchedAfter = allSongs.filter { $0.matchedSongId != nil }.count
            print("[LocalLibraryManager] After clear: \(matchedAfter) with matches")
            ErrorLogManager.shared.log("Cleared \(matchedBefore) matched song IDs", source: "LocalLibrary")
        } catch {
            print("[LocalLibraryManager] Failed to clear matched song IDs: \(error)")
            ErrorLogManager.shared.log("Failed to clear matched song IDs", details: error.localizedDescription, source: "LocalLibrary")
        }
    }
}
