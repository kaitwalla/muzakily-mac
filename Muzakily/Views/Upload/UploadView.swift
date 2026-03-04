import SwiftUI
import UniformTypeIdentifiers

struct UploadView: View {
    @EnvironmentObject var authManager: AuthManager
    @ObservedObject var uploadManager = UploadManager.shared

    @State private var isDragging = false
    @State private var showFilePicker = false

    var isAdmin: Bool {
        authManager.currentUser?.isAdmin ?? false
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Upload Music")
                    .font(.title)
                    .fontWeight(.bold)

                Spacer()

                if uploadManager.isUploading {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Uploading...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding()

            Divider()

            if !isAdmin {
                // Admin only message
                VStack(spacing: 16) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)

                    Text("Admin Access Required")
                        .font(.title2)

                    Text("Only administrators can upload music files.")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Upload interface
                VStack(spacing: 20) {
                    // Drop zone
                    dropZone

                    // File list
                    if !uploadManager.uploads.isEmpty {
                        fileList

                        // Actions
                        HStack {
                            Button("Clear Completed") {
                                uploadManager.clearCompleted()
                            }
                            .disabled(uploadManager.uploads.filter { $0.status == .completed }.isEmpty)

                            Spacer()

                            Button("Cancel All") {
                                uploadManager.cancelAll()
                            }
                            .disabled(!uploadManager.isUploading)

                            Button("Upload All") {
                                Task {
                                    await uploadManager.uploadAll()
                                }
                            }
                            .disabled(uploadManager.isUploading || uploadManager.uploads.filter { $0.status == .pending }.isEmpty)
                        }
                        .padding(.horizontal)
                    }
                }
                .padding()
            }
        }
        .background(Color(.windowBackgroundColor))
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: {
                var types: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff]
                if let flacType = UTType(filenameExtension: "flac") {
                    types.append(flacType)
                }
                return types
            }(),
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                uploadManager.addFiles(urls)
            case .failure:
                break
            }
        }
    }

    private var dropZone: some View {
        VStack(spacing: 16) {
            Image(systemName: isDragging ? "arrow.down.doc.fill" : "arrow.down.doc")
                .font(.system(size: 48))
                .foregroundColor(isDragging ? .accentColor : .secondary)

            Text("Drop audio files here")
                .font(.headline)
                .foregroundColor(isDragging ? .accentColor : .primary)

            Text("or")
                .foregroundColor(.secondary)

            Button("Choose Files") {
                showFilePicker = true
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 200)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    isDragging ? Color.accentColor : Color(.separatorColor),
                    style: StrokeStyle(lineWidth: 2, dash: [8])
                )
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isDragging ? Color.accentColor.opacity(0.1) : Color.clear)
                )
        )
        .onDrop(of: [.fileURL], isTargeted: $isDragging) { providers in
            handleDrop(providers: providers)
            return true
        }
    }

    private var fileList: some View {
        List {
            ForEach(uploadManager.uploads) { file in
                UploadFileRow(file: file) {
                    uploadManager.removeFile(file)
                }
            }
        }
        .listStyle(.bordered)
        .frame(height: 250)
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                if let error = error {
                    print("Failed to load dropped item: \(error.localizedDescription)")
                    return
                }

                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    print("Failed to convert dropped item to URL")
                    return
                }

                DispatchQueue.main.async {
                    uploadManager.addFiles([url])
                }
            }
        }
    }
}

struct UploadFileRow: View {
    let file: UploadFile
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Icon
            ZStack {
                Color(.controlBackgroundColor)
                Image(systemName: "music.note")
                    .foregroundColor(.secondary)
            }
            .frame(width: 40, height: 40)
            .cornerRadius(4)

            // File info
            VStack(alignment: .leading, spacing: 2) {
                Text(file.filename)
                    .lineLimit(1)

                Text(file.formattedSize)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Status
            switch file.status {
            case .pending:
                Image(systemName: "clock")
                    .foregroundColor(.secondary)

            case .uploading:
                ProgressView(value: file.progress)
                    .frame(width: 60)

            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)

            case .failed:
                HStack {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(.red)
                    if let error = file.error {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .lineLimit(1)
                    }
                }
            }

            // Remove button
            Button(role: .destructive) {
                onRemove()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    UploadView()
        .environmentObject(AuthManager.shared)
        .frame(width: 600, height: 500)
}
