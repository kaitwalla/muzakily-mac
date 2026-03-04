import Foundation
import AVFoundation
import MediaPlayer
import Combine

@MainActor
final class PlayerManager: ObservableObject {
    static let shared = PlayerManager()

    // MARK: - Published Properties

    @Published var currentSong: Song?
    @Published var queue: [Song] = []
    @Published var currentIndex: Int = 0
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var volume: Float = 0.5
    @Published var isShuffle = false
    @Published var repeatMode: RepeatMode = .off
    @Published var isLoading = false
    @Published var error: String?

    // MARK: - Private Properties

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var cancellables = Set<AnyCancellable>()
    private var originalQueue: [Song] = []
    private var playRecordedForCurrentSong = false

    private init() {
        setupRemoteCommands()
        setupNotifications()
    }

    deinit {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
        }
    }

    // MARK: - Playback Control

    func play(song: Song) async {
        isLoading = true
        error = nil

        do {
            // Priority: Downloaded > StreamCache > Local Library > Stream
            // Validate file existence before using local paths (they may be stale)
            let streamURL: URL
            var shouldCacheInBackground = false

            if let downloadedURL = DownloadManager.shared.getLocalPath(for: song.id),
               FileManager.default.fileExists(atPath: downloadedURL.path) {
                streamURL = downloadedURL
            } else if let cachedURL = StreamingCache.shared.getCachedPath(for: song.id),
                      FileManager.default.fileExists(atPath: cachedURL.path) {
                streamURL = cachedURL
            } else if let localURL = LocalLibraryManager.shared.getLocalPath(for: song.id),
                      FileManager.default.fileExists(atPath: localURL.path) {
                streamURL = localURL
            } else {
                let settings = AudioQualitySettings.shared
                streamURL = try await APIClient.shared.getStreamURL(
                    for: song.id,
                    format: settings.streamingFormat,
                    bitrate: settings.streamingBitrate
                )
                shouldCacheInBackground = true
            }

            // Stop current playback
            player?.pause()
            if let observer = timeObserver {
                player?.removeTimeObserver(observer)
                timeObserver = nil
            }

            // Create new player
            let playerItem = AVPlayerItem(url: streamURL)
            player = AVPlayer(playerItem: playerItem)
            player?.volume = volume

            // Clear previous subscriptions
            cancellables.removeAll()

            // Observe time
            setupTimeObserver()

            // Observe duration
            observePlayerItem(playerItem)

            // Start playback
            player?.play()
            currentSong = song
            isPlaying = true
            isLoading = false
            playRecordedForCurrentSong = false

            // Update Now Playing
            updateNowPlayingInfo()

            // Cache song in background while streaming
            if shouldCacheInBackground {
                StreamingCache.shared.cacheCurrentSong(song)
            }

        } catch {
            self.error = "Failed to play: \(error.localizedDescription)"
            isLoading = false
        }
    }

    func play(songs: [Song], startingAt index: Int = 0) async {
        guard !songs.isEmpty, index < songs.count else { return }

        originalQueue = songs
        queue = isShuffle ? songs.shuffled() : songs
        currentIndex = isShuffle ? queue.firstIndex(of: songs[index]) ?? 0 : index

        await play(song: queue[currentIndex])

        // Pre-fetch upcoming songs
        StreamingCache.shared.prefetchQueue(queue, currentIndex: currentIndex)
    }

    func togglePlayPause() {
        guard player != nil else { return }

        if isPlaying {
            player?.pause()
            isPlaying = false
        } else {
            player?.play()
            isPlaying = true
        }

        updateNowPlayingInfo()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func resume() {
        player?.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func stop() {
        player?.pause()
        player = nil
        currentSong = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        queue = []
        currentIndex = 0
        updateNowPlayingInfo()
    }

    func playNext() {
        guard !queue.isEmpty else { return }

        if currentIndex < queue.count - 1 {
            currentIndex += 1
            Task {
                await play(song: queue[currentIndex])
                // Pre-fetch upcoming songs after advancing
                StreamingCache.shared.prefetchQueue(queue, currentIndex: currentIndex)
            }
        } else if repeatMode == .all {
            currentIndex = 0
            Task {
                await play(song: queue[currentIndex])
                // Pre-fetch upcoming songs after wrapping
                StreamingCache.shared.prefetchQueue(queue, currentIndex: currentIndex)
            }
        }
    }

    func playPrevious() {
        guard !queue.isEmpty else { return }

        // If more than 3 seconds in, restart song
        if currentTime > 3 {
            seek(to: 0)
            return
        }

        if currentIndex > 0 {
            currentIndex -= 1
            Task {
                await play(song: queue[currentIndex])
                // Pre-fetch upcoming songs after going back
                StreamingCache.shared.prefetchQueue(queue, currentIndex: currentIndex)
            }
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            Task {
                await play(song: queue[currentIndex])
                // Pre-fetch upcoming songs after wrapping
                StreamingCache.shared.prefetchQueue(queue, currentIndex: currentIndex)
            }
        }
    }

    func seek(to time: TimeInterval) {
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        player?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = time
        updateNowPlayingInfo()
    }

    func seek(toPercent percent: Double) {
        let time = duration * percent
        seek(to: time)
    }

    // MARK: - Queue Management

    func addToQueue(_ song: Song) {
        queue.append(song)
        originalQueue.append(song)
    }

    func addToQueue(_ songs: [Song]) {
        queue.append(contentsOf: songs)
        originalQueue.append(contentsOf: songs)
    }

    func playNext(_ song: Song) {
        if queue.isEmpty {
            queue.append(song)
        } else {
            queue.insert(song, at: currentIndex + 1)
        }
    }

    func removeFromQueue(at index: Int) {
        guard index < queue.count, index != currentIndex else { return }
        queue.remove(at: index)
        if index < currentIndex {
            currentIndex -= 1
        }
    }

    func clearQueue() {
        queue = []
        currentIndex = 0
    }

    // MARK: - Modes

    func toggleShuffle() {
        isShuffle.toggle()

        if isShuffle {
            // Save current song, shuffle rest
            if let current = currentSong {
                var remaining = queue.filter { $0.id != current.id }
                remaining.shuffle()
                queue = [current] + remaining
                currentIndex = 0
            }
        } else {
            // Restore original order
            if let current = currentSong, let originalIndex = originalQueue.firstIndex(of: current) {
                queue = originalQueue
                currentIndex = originalIndex
            }
        }
    }

    func toggleRepeat() {
        switch repeatMode {
        case .off:
            repeatMode = .all
        case .all:
            repeatMode = .one
        case .one:
            repeatMode = .off
        }
    }

    // MARK: - Volume

    func setVolume(_ newVolume: Float) {
        volume = max(0, min(1, newVolume))
        player?.volume = volume
    }

    func adjustVolume(by delta: Float) {
        setVolume(volume + delta)
    }

    // MARK: - Private Methods

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                self?.currentTime = time.seconds
                self?.checkAndRecordPlay()
            }
        }
    }

    private func checkAndRecordPlay() {
        guard !playRecordedForCurrentSong,
              let song = currentSong,
              duration > 0 else { return }

        // Standard scrobble threshold: 30 seconds or 50% of song, whichever is less
        let threshold = min(30, duration * 0.5)

        if currentTime >= threshold {
            playRecordedForCurrentSong = true

            // Update current song's play count locally
            currentSong = song.withPlayCount(song.playCount + 1)

            // Notify LibraryViewModel to update its data
            NotificationCenter.default.post(
                name: .songPlayRecorded,
                object: nil,
                userInfo: ["songId": song.id]
            )

            // Record play on server (fire-and-forget)
            Task {
                await APIClient.shared.recordPlay(songId: song.id)
            }
        }
    }

    private func observePlayerItem(_ item: AVPlayerItem) {
        item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                if status == .readyToPlay {
                    self?.duration = item.duration.seconds.isFinite ? item.duration.seconds : 0
                }
            }
            .store(in: &cancellables)
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handlePlaybackEnded()
            }
        }
    }

    private func handlePlaybackEnded() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player?.play()
        case .all:
            playNext()
        case .off:
            if currentIndex < queue.count - 1 {
                playNext()
            } else {
                isPlaying = false
            }
        }
    }

    // MARK: - Remote Commands

    private func setupRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.resume()
            }
            return .success
        }

        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.pause()
            }
            return .success
        }

        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.togglePlayPause()
            }
            return .success
        }

        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.playNext()
            }
            return .success
        }

        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.playPrevious()
            }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in
                self?.seek(to: event.positionTime)
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        var info = [String: Any]()

        if let song = currentSong {
            info[MPMediaItemPropertyTitle] = song.title
            info[MPMediaItemPropertyArtist] = song.displayArtist
            info[MPMediaItemPropertyAlbumTitle] = song.displayAlbum
            info[MPMediaItemPropertyPlaybackDuration] = duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
            info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        // Update Handoff activity
        HandoffManager.shared.updateNowPlayingActivity(
            song: currentSong,
            isPlaying: isPlaying,
            position: currentTime
        )
    }
}

enum RepeatMode {
    case off
    case all
    case one

    var iconName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var isActive: Bool {
        self != .off
    }
}
