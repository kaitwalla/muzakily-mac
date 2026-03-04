import Foundation
import Combine

struct UploadFile: Identifiable {
    let id = UUID()
    let url: URL
    var progress: Double = 0
    var status: UploadStatus = .pending
    var error: String?

    var filename: String {
        url.lastPathComponent
    }

    var fileSize: Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

enum UploadStatus {
    case pending
    case uploading
    case completed
    case failed
}

@MainActor
final class UploadManager: ObservableObject {
    static let shared = UploadManager()

    @Published var uploads: [UploadFile] = []
    @Published var isUploading = false
    @Published var totalProgress: Double = 0

    private var uploadTasks: [UUID: Task<Void, Never>] = [:]

    private let supportedTypes = ["mp3", "m4a", "flac", "wav", "aac", "ogg", "opus", "wma", "alac"]

    private init() {}

    // MARK: - Upload Operations

    func addFiles(_ urls: [URL]) {
        for url in urls {
            guard supportedTypes.contains(url.pathExtension.lowercased()) else {
                continue
            }

            let file = UploadFile(url: url)
            uploads.append(file)
        }
    }

    func removeFile(_ file: UploadFile) {
        if let index = uploads.firstIndex(where: { $0.id == file.id }) {
            // Cancel if uploading
            uploadTasks[file.id]?.cancel()
            uploadTasks.removeValue(forKey: file.id)

            uploads.remove(at: index)
        }
    }

    func clearCompleted() {
        uploads.removeAll { $0.status == .completed }
    }

    func uploadAll() async {
        guard !uploads.isEmpty else { return }
        isUploading = true

        // Collect pending file IDs upfront to avoid index invalidation across await
        let pendingIds = uploads.filter { $0.status == .pending }.map(\.id)
        for fileId in pendingIds {
            guard let index = uploads.firstIndex(where: { $0.id == fileId }),
                  uploads[index].status == .pending else { continue }
            await upload(at: index)
        }

        isUploading = false
        updateTotalProgress()
    }

    func upload(at index: Int) async {
        guard index < uploads.count else { return }

        uploads[index].status = .uploading
        uploads[index].progress = 0

        let file = uploads[index]
        let fileId = file.id

        let task = Task { @MainActor [weak self] in
            guard let self = self else { return }

            do {
                try Task.checkCancellation()

                guard let baseURL = KeychainHelper.shared.getBaseURL(),
                      let url = URL(string: baseURL + APIConfig.Endpoints.upload),
                      let token = KeychainHelper.shared.getToken() else {
                    throw UploadError.invalidConfiguration
                }

                // Read file data - for very large files, consider streaming
                // For now, we load into memory but this works for most audio files
                let fileData = try Data(contentsOf: file.url)

                try Task.checkCancellation()

                // Create multipart form data
                let boundary = UUID().uuidString
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

                var body = Data()

                // Add file data with correct MIME type
                let mimeType = self.mimeTypeForExtension(file.url.pathExtension.lowercased())
                // Sanitize filename to prevent header injection
                let sanitizedFilename = file.filename
                    .replacingOccurrences(of: "\"", with: "_")
                    .replacingOccurrences(of: "\r", with: "")
                    .replacingOccurrences(of: "\n", with: "")
                body.append("--\(boundary)\r\n".data(using: .utf8)!)
                body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(sanitizedFilename)\"\r\n".data(using: .utf8)!)
                body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
                body.append(fileData)
                body.append("\r\n".data(using: .utf8)!)
                body.append("--\(boundary)--\r\n".data(using: .utf8)!)

                try Task.checkCancellation()

                // Create upload task with progress
                let (_, response) = try await URLSession.shared.upload(for: request, from: body)

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw UploadError.invalidResponse
                }

                if httpResponse.statusCode == 200 || httpResponse.statusCode == 201 {
                    if let idx = self.uploads.firstIndex(where: { $0.id == fileId }) {
                        self.uploads[idx].status = .completed
                        self.uploads[idx].progress = 1.0
                    }
                } else {
                    throw UploadError.serverError(httpResponse.statusCode)
                }

            } catch is CancellationError {
                // Task was cancelled via Swift concurrency
                if let idx = self.uploads.firstIndex(where: { $0.id == fileId }),
                   self.uploads[idx].status == .uploading {
                    self.uploads[idx].status = .pending
                    self.uploads[idx].progress = 0
                }
            } catch let urlError as URLError where urlError.code == .cancelled {
                // URLSession task was cancelled
                if let idx = self.uploads.firstIndex(where: { $0.id == fileId }),
                   self.uploads[idx].status == .uploading {
                    self.uploads[idx].status = .pending
                    self.uploads[idx].progress = 0
                }
            } catch {
                if let idx = self.uploads.firstIndex(where: { $0.id == fileId }),
                   self.uploads[idx].status == .uploading {
                    self.uploads[idx].status = .failed
                    self.uploads[idx].error = error.localizedDescription
                }
            }

            self.uploadTasks.removeValue(forKey: fileId)
            self.updateTotalProgress()
        }

        uploadTasks[fileId] = task
        await task.value
    }

    private func updateTotalProgress() {
        guard !uploads.isEmpty else {
            totalProgress = 0
            return
        }

        let total = uploads.reduce(0.0) { $0 + $1.progress }
        totalProgress = total / Double(uploads.count)
    }

    func cancelAll() {
        // Cancel all running upload tasks
        for task in uploadTasks.values {
            task.cancel()
        }
        uploadTasks.removeAll()

        for index in uploads.indices {
            if uploads[index].status == .uploading {
                uploads[index].status = .pending
                uploads[index].progress = 0
            }
        }

        isUploading = false
    }

    // MARK: - MIME Type Helper

    private func mimeTypeForExtension(_ ext: String) -> String {
        switch ext {
        case "mp3":
            return "audio/mpeg"
        case "m4a":
            return "audio/mp4"
        case "aac":
            return "audio/aac"
        case "flac":
            return "audio/flac"
        case "wav":
            return "audio/wav"
        case "ogg":
            return "audio/ogg"
        case "opus":
            return "audio/opus"
        case "wma":
            return "audio/x-ms-wma"
        case "alac":
            return "audio/x-alac"
        default:
            return "application/octet-stream"
        }
    }
}

enum UploadError: LocalizedError {
    case invalidConfiguration
    case invalidResponse
    case serverError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Invalid server configuration"
        case .invalidResponse:
            return "Invalid server response"
        case .serverError(let code):
            return "Server error: \(code)"
        }
    }
}

