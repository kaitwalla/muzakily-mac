import SwiftUI

struct AudioQualitySettingsView: View {
    @ObservedObject private var settings = AudioQualitySettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Streaming Quality
            VStack(alignment: .leading, spacing: 8) {
                Text("Streaming")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                HStack {
                    Picker("Format", selection: $settings.streamingFormat) {
                        ForEach(AudioFormat.allCases, id: \.self) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 140)

                    if settings.streamingFormat != .original {
                        Picker("Bitrate", selection: $settings.streamingBitrate) {
                            ForEach(AudioBitrate.allCases, id: \.self) { bitrate in
                                Text(bitrate.displayName).tag(bitrate)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 120)
                    }
                }

                Text(streamingDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Download Quality
            VStack(alignment: .leading, spacing: 8) {
                Text("Downloads")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                HStack {
                    Picker("Format", selection: $settings.downloadFormat) {
                        ForEach(AudioFormat.allCases, id: \.self) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 140)

                    if settings.downloadFormat != .original {
                        Picker("Bitrate", selection: $settings.downloadBitrate) {
                            ForEach(AudioBitrate.allCases, id: \.self) { bitrate in
                                Text(bitrate.displayName).tag(bitrate)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 120)
                    }
                }

                Text(downloadDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var streamingDescription: String {
        switch settings.streamingFormat {
        case .original:
            return "Stream in original quality (FLAC, MP3, etc.). Uses more data but best quality."
        case .mp3:
            return "Transcode to MP3 at \(settings.streamingBitrate.displayName). Good compatibility."
        case .aac:
            return "Transcode to AAC at \(settings.streamingBitrate.displayName). Better quality at same bitrate."
        }
    }

    private var downloadDescription: String {
        switch settings.downloadFormat {
        case .original:
            return "Download original files. Uses more storage but preserves quality."
        case .mp3:
            return "Convert to MP3 at \(settings.downloadBitrate.displayName). Saves storage space."
        case .aac:
            return "Convert to AAC at \(settings.downloadBitrate.displayName). Good quality, smaller files."
        }
    }
}

#Preview {
    AudioQualitySettingsView()
        .padding()
        .frame(width: 400)
}
