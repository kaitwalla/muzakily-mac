import Foundation
import AVFoundation

enum TranscodeError: LocalizedError {
    case invalidInput
    case exportFailed(String)
    case unsupportedFormat

    var errorDescription: String? {
        switch self {
        case .invalidInput:
            return "Invalid input file"
        case .exportFailed(let reason):
            return "Export failed: \(reason)"
        case .unsupportedFormat:
            return "Unsupported format for transcoding"
        }
    }
}

@MainActor
final class AudioTranscoder: ObservableObject {
    static let shared = AudioTranscoder()

    @Published var isTranscoding = false
    @Published var progress: Double = 0
    @Published var currentFile: String?

    private var exportSession: AVAssetExportSession?

    private init() {}

    func transcode(
        inputURL: URL,
        outputURL: URL,
        format: TranscodeFormat,
        progressHandler: ((Double) -> Void)? = nil
    ) async throws {
        guard format != .original else {
            // Just copy the file, removing existing if necessary
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            try FileManager.default.copyItem(at: inputURL, to: outputURL)
            return
        }

        let asset = AVURLAsset(url: inputURL)

        // Check if file needs transcoding (already MP3 at desired bitrate might skip)
        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: presetName(for: format)
        ) else {
            throw TranscodeError.unsupportedFormat
        }

        self.exportSession = exportSession

        // Note: AVAssetExportSession doesn't support MP3 output directly.
        // We export to M4A (AAC) which is widely supported and offers similar compression.
        let outputURLWithExtension = outputURL.deletingPathExtension().appendingPathExtension("m4a")

        // Remove existing file if present (AVAssetExportSession fails if file exists)
        if FileManager.default.fileExists(atPath: outputURLWithExtension.path) {
            try FileManager.default.removeItem(at: outputURLWithExtension)
        }

        exportSession.outputURL = outputURLWithExtension
        exportSession.outputFileType = .m4a
        exportSession.shouldOptimizeForNetworkUse = false

        // Configure audio settings
        if let audioMix = try? await createAudioMix(for: asset, bitrate: format.bitrate ?? 320) {
            exportSession.audioMix = audioMix
        }

        isTranscoding = true
        currentFile = inputURL.lastPathComponent

        // Progress monitoring using MainActor isolation
        let progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, let session = self.exportSession else { return }
                let progress = Double(session.progress)
                self.progress = progress
                progressHandler?(progress)
            }
        }

        await exportSession.export()

        progressTimer.invalidate()
        isTranscoding = false
        currentFile = nil

        switch exportSession.status {
        case .completed:
            return
        case .failed:
            throw TranscodeError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown error")
        case .cancelled:
            throw TranscodeError.exportFailed("Export cancelled")
        default:
            throw TranscodeError.exportFailed("Unexpected export status")
        }
    }

    func cancel() {
        exportSession?.cancelExport()
    }

    private func presetName(for format: TranscodeFormat) -> String {
        // AVAssetExportSession presets for audio
        switch format {
        case .mp3320, .mp3256:
            return AVAssetExportPresetAppleM4A  // Will be converted to MP3
        case .mp3192:
            return AVAssetExportPresetAppleM4A
        case .original:
            return AVAssetExportPresetPassthrough
        }
    }

    private func createAudioMix(for asset: AVAsset, bitrate: Int) async throws -> AVAudioMix? {
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else { return nil }

        let audioMix = AVMutableAudioMix()
        let inputParams = AVMutableAudioMixInputParameters(track: audioTrack)

        // Note: AVAssetExportSession doesn't directly support bitrate control
        // For precise bitrate control, use AVAssetWriter instead
        audioMix.inputParameters = [inputParams]

        return audioMix
    }
}
