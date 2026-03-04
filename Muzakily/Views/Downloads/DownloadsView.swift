import SwiftUI
import SwiftData

struct DownloadsView: View {
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var playerManager: PlayerManager
    @StateObject private var downloadManager = DownloadManager.shared

    @Query(sort: \DownloadedSong.downloadedAt, order: .reverse)
    private var downloads: [DownloadedSong]

    @State private var selectedDownloads: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Downloads")
                        .font(.title)
                        .fontWeight(.bold)

                    Text("\(downloads.count) songs - \(totalSize)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if !downloadManager.activeDownloads.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("\(downloadManager.activeDownloads.count) downloading")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding()

            Divider()

            // Download list
            if downloads.isEmpty && downloadManager.activeDownloads.isEmpty {
                emptyState
            } else {
                downloadList
            }
        }
        .background(Color(.windowBackgroundColor))
    }

    private var totalSize: String {
        let total = downloads.reduce(0) { $0 + $1.fileSize }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No downloads yet")
                .font(.title2)
                .foregroundColor(.secondary)
            Text("Download songs to listen offline")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var downloadList: some View {
        List(selection: $selectedDownloads) {
            // Active downloads - sort by id for deterministic order
            if !downloadManager.activeDownloads.isEmpty {
                Section("Downloading") {
                    ForEach(Array(downloadManager.activeDownloads.values).sorted(by: { $0.id < $1.id }), id: \.id) { task in
                        ActiveDownloadRow(task: task)
                    }
                }
            }

            // Completed downloads
            Section("Downloaded") {
                ForEach(downloads) { download in
                    DownloadedSongRow(download: download)
                        .tag(download.songId)
                }
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty {
                Button("Play") {
                    let selectedDownloadsList = downloads.filter { ids.contains($0.songId) }
                    if !selectedDownloadsList.isEmpty {
                        let songs = selectedDownloadsList.map { download in
                            Song(
                                id: download.songId,
                                title: download.title,
                                length: Double(download.duration),
                                artistName: download.artistName,
                                albumName: download.albumName
                            )
                        }
                        Task {
                            await playerVM.play(songs: songs, startingAt: 0)
                        }
                    }
                }

                Divider()

                Button("Delete", role: .destructive) {
                    Task {
                        for id in ids {
                            await downloadManager.deleteDownload(songId: id)
                        }
                    }
                }
            }
        }
    }
}

struct ActiveDownloadRow: View {
    let task: DownloadTask

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Color(.controlBackgroundColor)
                Image(systemName: "music.note")
                    .foregroundColor(.secondary)
            }
            .frame(width: 40, height: 40)
            .cornerRadius(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.song.title)
                    .lineLimit(1)

                Text(task.song.displayArtist)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            switch task.state {
            case .downloading(let progress):
                ProgressView(value: progress)
                    .frame(width: 60)
            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            case .failed(let error):
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundColor(.red)
                    .help(error)
            case .idle:
                ProgressView()
                    .scaleEffect(0.7)
            }
        }
        .padding(.vertical, 4)
    }
}

struct DownloadedSongRow: View {
    let download: DownloadedSong
    @ObservedObject var playerManager = PlayerManager.shared

    var isPlaying: Bool {
        playerManager.currentSong?.id == download.songId
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Color(.controlBackgroundColor)
                Image(systemName: "music.note")
                    .foregroundColor(.secondary)
            }
            .frame(width: 40, height: 40)
            .cornerRadius(4)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    if isPlaying {
                        Image(systemName: playerManager.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                            .foregroundColor(.accentColor)
                            .font(.caption)
                    }

                    Text(download.title)
                        .lineLimit(1)
                }

                Text(download.artistName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(download.formattedDuration)
                .font(.caption)
                .foregroundColor(.secondary)
                .monospacedDigit()

            Text(download.formattedFileSize)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    DownloadsView()
        .environmentObject(PlayerViewModel())
        .environmentObject(PlayerManager.shared)
        .modelContainer(for: DownloadedSong.self, inMemory: true)
}
