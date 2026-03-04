import Foundation

/// Audio format options for streaming and downloads
enum AudioFormat: String, CaseIterable, Codable {
    case original = "original"
    case mp3 = "mp3"
    case aac = "aac"

    var displayName: String {
        switch self {
        case .original: return "Original"
        case .mp3: return "MP3"
        case .aac: return "AAC"
        }
    }

    var fileExtension: String {
        switch self {
        case .original: return "" // Will use source format
        case .mp3: return "mp3"
        case .aac: return "m4a"
        }
    }
}

/// Bitrate options for transcoded audio
enum AudioBitrate: Int, CaseIterable, Codable {
    case low = 128
    case medium = 192
    case high = 256
    case highest = 320

    var displayName: String {
        "\(rawValue) kbps"
    }

    var qualityDescription: String {
        switch self {
        case .low: return "Low (saves data)"
        case .medium: return "Medium"
        case .high: return "High (default)"
        case .highest: return "Highest"
        }
    }
}

/// Manages audio quality preferences for streaming and downloads
@MainActor
final class AudioQualitySettings: ObservableObject {
    static let shared = AudioQualitySettings()

    // MARK: - UserDefaults Keys

    private static let streamingFormatKey = "audioQuality.streaming.format"
    private static let streamingBitrateKey = "audioQuality.streaming.bitrate"
    private static let downloadFormatKey = "audioQuality.download.format"
    private static let downloadBitrateKey = "audioQuality.download.bitrate"

    // MARK: - Published Properties

    @Published var streamingFormat: AudioFormat {
        didSet {
            UserDefaults.standard.set(streamingFormat.rawValue, forKey: Self.streamingFormatKey)
        }
    }

    @Published var streamingBitrate: AudioBitrate {
        didSet {
            UserDefaults.standard.set(streamingBitrate.rawValue, forKey: Self.streamingBitrateKey)
        }
    }

    @Published var downloadFormat: AudioFormat {
        didSet {
            UserDefaults.standard.set(downloadFormat.rawValue, forKey: Self.downloadFormatKey)
        }
    }

    @Published var downloadBitrate: AudioBitrate {
        didSet {
            UserDefaults.standard.set(downloadBitrate.rawValue, forKey: Self.downloadBitrateKey)
        }
    }

    // MARK: - Initialization

    private init() {
        // Load streaming format
        if let savedFormat = UserDefaults.standard.string(forKey: Self.streamingFormatKey),
           let format = AudioFormat(rawValue: savedFormat) {
            self.streamingFormat = format
        } else {
            self.streamingFormat = .original
        }

        // Load streaming bitrate
        let savedBitrate = UserDefaults.standard.integer(forKey: Self.streamingBitrateKey)
        if savedBitrate > 0, let bitrate = AudioBitrate(rawValue: savedBitrate) {
            self.streamingBitrate = bitrate
        } else {
            self.streamingBitrate = .high
        }

        // Load download format
        if let savedFormat = UserDefaults.standard.string(forKey: Self.downloadFormatKey),
           let format = AudioFormat(rawValue: savedFormat) {
            self.downloadFormat = format
        } else {
            self.downloadFormat = .original
        }

        // Load download bitrate
        let savedDownloadBitrate = UserDefaults.standard.integer(forKey: Self.downloadBitrateKey)
        if savedDownloadBitrate > 0, let bitrate = AudioBitrate(rawValue: savedDownloadBitrate) {
            self.downloadBitrate = bitrate
        } else {
            self.downloadBitrate = .high
        }
    }

    // MARK: - Helpers

    /// Returns query items for streaming URL based on current settings
    var streamingQueryItems: [URLQueryItem]? {
        guard streamingFormat != .original else { return nil }

        return [
            URLQueryItem(name: "format", value: streamingFormat.rawValue),
            URLQueryItem(name: "bitrate", value: String(streamingBitrate.rawValue))
        ]
    }

    /// Returns query items for download URL based on current settings
    var downloadQueryItems: [URLQueryItem]? {
        guard downloadFormat != .original else { return nil }

        return [
            URLQueryItem(name: "format", value: downloadFormat.rawValue),
            URLQueryItem(name: "bitrate", value: String(downloadBitrate.rawValue))
        ]
    }

    /// Cache key suffix for current streaming quality (empty if original)
    var streamingCacheKeySuffix: String {
        guard streamingFormat != .original else { return "" }
        return "_\(streamingFormat.rawValue)_\(streamingBitrate.rawValue)"
    }

    /// Cache key suffix for current download quality (empty if original)
    var downloadCacheKeySuffix: String {
        guard downloadFormat != .original else { return "" }
        return "_\(downloadFormat.rawValue)_\(downloadBitrate.rawValue)"
    }
}
