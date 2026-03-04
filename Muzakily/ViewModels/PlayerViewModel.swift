import Foundation
import SwiftUI
import Combine

@MainActor
class PlayerViewModel: ObservableObject {
    @Published var showFullPlayer = false

    private let playerManager: PlayerManager
    private var cancellables = Set<AnyCancellable>()

    init(playerManager: PlayerManager? = nil) {
        self.playerManager = playerManager ?? PlayerManager.shared

        self.playerManager.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    // MARK: - Computed Properties

    var currentSong: Song? {
        playerManager.currentSong
    }

    var isPlaying: Bool {
        playerManager.isPlaying
    }

    var currentTime: TimeInterval {
        playerManager.currentTime
    }

    var duration: TimeInterval {
        playerManager.duration
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return currentTime / duration
    }

    var volume: Float {
        playerManager.volume
    }

    var isShuffle: Bool {
        playerManager.isShuffle
    }

    var repeatMode: RepeatMode {
        playerManager.repeatMode
    }

    var queue: [Song] {
        playerManager.queue
    }

    var currentIndex: Int {
        playerManager.currentIndex
    }

    var isLoading: Bool {
        playerManager.isLoading
    }

    // MARK: - Formatted Strings

    var currentTimeString: String {
        formatTime(currentTime)
    }

    var durationString: String {
        formatTime(duration)
    }

    var remainingTimeString: String {
        formatTime(duration - currentTime)
    }

    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // MARK: - Actions

    func play(song: Song) async {
        await playerManager.play(song: song)
    }

    func play(songs: [Song], startingAt index: Int = 0) async {
        await playerManager.play(songs: songs, startingAt: index)
    }

    func togglePlayPause() {
        playerManager.togglePlayPause()
    }

    func playNext() {
        playerManager.playNext()
    }

    func playPrevious() {
        playerManager.playPrevious()
    }

    func seek(to time: TimeInterval) {
        playerManager.seek(to: time)
    }

    func seekToPercent(_ percent: Double) {
        playerManager.seek(toPercent: percent)
    }

    func setVolume(_ volume: Float) {
        playerManager.setVolume(volume)
    }

    func toggleShuffle() {
        playerManager.toggleShuffle()
    }

    func toggleRepeat() {
        playerManager.toggleRepeat()
    }

    func addToQueue(_ song: Song) {
        playerManager.addToQueue(song)
    }

    func playNextInQueue(_ song: Song) {
        playerManager.playNext(song)
    }

    func stop() {
        playerManager.stop()
    }
}
