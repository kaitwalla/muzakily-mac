import Foundation
import AppKit

@MainActor
final class HandoffManager: ObservableObject {
    static let shared = HandoffManager()

    static let activityType = "com.muzakily.nowplaying"

    @Published var currentActivity: NSUserActivity?

    private init() {}

    // MARK: - Activity Management

    func updateNowPlayingActivity(song: Song?, isPlaying: Bool, position: TimeInterval) {
        guard let song = song else {
            invalidateCurrentActivity()
            return
        }

        let activity: NSUserActivity
        if let existing = currentActivity {
            activity = existing
        } else {
            activity = NSUserActivity(activityType: Self.activityType)
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = false
            activity.isEligibleForPublicIndexing = false
            currentActivity = activity
        }

        activity.title = "Now Playing: \(song.title)"

        activity.userInfo = [
            "songId": song.id,
            "songTitle": song.title,
            "artistName": song.displayArtist,
            "albumName": song.displayAlbum,
            "isPlaying": isPlaying,
            "position": position,
            "timestamp": Date().timeIntervalSince1970
        ]

        activity.needsSave = true
        activity.becomeCurrent()
    }

    func invalidateCurrentActivity() {
        currentActivity?.invalidate()
        currentActivity = nil
    }

    // MARK: - Incoming Handoff

    func handleIncomingActivity(_ activity: NSUserActivity) {
        guard activity.activityType == Self.activityType,
              let userInfo = activity.userInfo else {
            return
        }

        guard let songId = userInfo["songId"] as? String,
              let position = userInfo["position"] as? TimeInterval,
              let isPlaying = userInfo["isPlaying"] as? Bool else {
            return
        }

        // Resume playback from the handed-off state
        Task {
            await resumeFromHandoff(songId: songId, position: position, shouldPlay: isPlaying)
        }
    }

    @Published var handoffError: String?

    private func resumeFromHandoff(songId: String, position: TimeInterval, shouldPlay: Bool) async {
        handoffError = nil

        do {
            // Fetch the song
            let response: SingleSongResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.song(songId)
            )

            let song = response.data

            // Play the song
            await PlayerManager.shared.play(song: song)

            // Seek to position
            PlayerManager.shared.seek(to: position)

            // Pause if it wasn't playing
            if !shouldPlay {
                PlayerManager.shared.pause()
            }
        } catch {
            handoffError = "Failed to resume from handoff: \(error.localizedDescription)"
            print("Failed to resume from handoff: \(error)")
        }
    }
}
