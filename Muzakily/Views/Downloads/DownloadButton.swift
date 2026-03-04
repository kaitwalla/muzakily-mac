import SwiftUI

struct DownloadButton: View {
    let song: Song
    @ObservedObject var downloadManager = DownloadManager.shared

    var isDownloaded: Bool {
        downloadManager.isDownloaded(songId: song.id)
    }

    /// True only for in-progress states, not terminal states like .failed
    var isDownloading: Bool {
        guard let state = downloadManager.activeDownloads[song.id]?.state else { return false }
        switch state {
        case .downloading, .idle:
            return true
        case .completed, .failed:
            return false
        }
    }

    var downloadState: DownloadState? {
        downloadManager.activeDownloads[song.id]?.state
    }

    var isFailed: Bool {
        if case .failed = downloadState { return true }
        return false
    }

    var helpText: String {
        if isDownloaded { return "Downloaded" }
        switch downloadState {
        case .downloading: return "Downloading…"
        case .failed: return "Download failed — tap to retry"
        case .idle: return "Queued for download"
        case .completed: return "Downloaded"
        case .none: return "Download for offline playback"
        }
    }

    var body: some View {
        Button {
            if isDownloaded {
                // Already downloaded - could show info or delete
            } else if !isDownloading || isFailed {
                // Allow download if not in progress, or retry if failed
                Task {
                    await downloadManager.download(song: song)
                }
            }
        } label: {
            if isDownloaded {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if let state = downloadState {
                switch state {
                case .downloading(let progress):
                    ZStack {
                        Circle()
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(Color.accentColor, lineWidth: 2)
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.2), value: progress)
                    }
                    .frame(width: 16, height: 16)
                case .completed:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .failed:
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                case .idle:
                    // Queued but not yet started - show clock icon instead of spinner
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                }
            } else {
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

#Preview {
    DownloadButton(song: Song(
        id: "test-uuid",
        title: "Test Song",
        length: 180,
        artistName: nil,
        albumName: nil
    ))
}
