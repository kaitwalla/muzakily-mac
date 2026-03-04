import SwiftUI

struct SyncProgressView: View {
    @ObservedObject var syncManager = DeviceSyncManager.shared
    @ObservedObject var transcoder = AudioTranscoder.shared

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.title)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading) {
                    Text("Syncing to Device")
                        .font(.headline)

                    Text(syncManager.progress.phase.rawValue)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()
            }

            // Progress
            VStack(spacing: 8) {
                ProgressView(value: syncManager.progress.progress)

                HStack {
                    Text("\(syncManager.progress.processedCount) of \(syncManager.progress.totalCount) files")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Spacer()

                    Text("\(Int(syncManager.progress.progress * 100))%")
                        .font(.caption)
                        .fontWeight(.medium)
                }
            }

            // Current file
            if let currentFile = syncManager.progress.currentFile {
                HStack {
                    Image(systemName: "doc.fill")
                        .foregroundColor(.secondary)

                    Text(currentFile)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(4)
            }

            // Status icon
            if syncManager.progress.phase == .completed {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Sync completed successfully")
                        .font(.subheadline)
                }
            } else if syncManager.progress.phase == .failed {
                HStack {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.red)
                    Text(syncManager.error ?? "Sync failed")
                        .font(.subheadline)
                        .foregroundColor(.red)
                }
            }

            // Transcoding status
            if transcoder.isTranscoding {
                HStack {
                    ProgressView()
                        .scaleEffect(0.7)

                    VStack(alignment: .leading) {
                        if let currentFile = transcoder.currentFile {
                            Text("Transcoding: \(currentFile)")
                                .font(.caption)
                                .lineLimit(1)
                        } else {
                            Text("Transcoding...")
                                .font(.caption)
                        }

                        ProgressView(value: transcoder.progress)
                            .frame(width: 100)
                    }
                }
            }
        }
        .padding()
        .frame(width: 350)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(12)
        .shadow(radius: 8)
    }
}

#Preview {
    SyncProgressView()
}
