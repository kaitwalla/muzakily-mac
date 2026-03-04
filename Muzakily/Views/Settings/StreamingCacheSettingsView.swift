import SwiftUI

struct StreamingCacheSettingsView: View {
    @ObservedObject private var streamingCache = StreamingCache.shared

    @State private var showClearConfirmation = false
    @State private var isClearing = false

    // Slider value in GB (0.5 to 20)
    @State private var cacheSizeGB: Double = 2.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Cache Stats
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(streamingCache.cachedSongCount) songs cached")
                        .font(.subheadline)

                    Text("\(formattedCacheSize) of \(formattedCacheLimit)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if streamingCache.isDownloading {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text("Caching...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Usage Bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: 8)

                    // Fill
                    RoundedRectangle(cornerRadius: 4)
                        .fill(usageColor)
                        .frame(width: geometry.size.width * usagePercent, height: 8)
                }
            }
            .frame(height: 8)

            // Size Limit Slider
            VStack(alignment: .leading, spacing: 4) {
                Text("Cache Size Limit: \(formattedSliderValue)")
                    .font(.subheadline)

                HStack {
                    Text("500 MB")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Slider(value: $cacheSizeGB, in: 0.5...1024, step: 0.5)
                        .onChange(of: cacheSizeGB) { _, newValue in
                            streamingCache.cacheSizeLimitMB = Int(newValue * 1024)
                        }

                    Text("1 TB")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            // Clear Cache Button
            HStack {
                Button(role: .destructive) {
                    showClearConfirmation = true
                } label: {
                    if isClearing {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Text("Clear Streaming Cache")
                    }
                }
                .disabled(isClearing || streamingCache.cachedSongCount == 0)

                Spacer()
            }

            Text("Streaming cache stores songs temporarily while playing. Unlike Downloads, cached files are automatically removed when space is needed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear {
            // Initialize slider from current setting
            cacheSizeGB = Double(streamingCache.cacheSizeLimitMB) / 1024.0
        }
        .confirmationDialog(
            "Clear Streaming Cache?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Cache", role: .destructive) {
                clearCache()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will delete all \(streamingCache.cachedSongCount) cached songs. Downloads will not be affected.")
        }
    }

    // MARK: - Computed Properties

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: streamingCache.currentCacheSize, countStyle: .file)
    }

    private var formattedCacheLimit: String {
        ByteCountFormatter.string(fromByteCount: streamingCache.cacheSizeLimitBytes, countStyle: .file)
    }

    private var formattedSliderValue: String {
        if cacheSizeGB >= 1 {
            return String(format: "%.1f GB", cacheSizeGB)
        } else {
            return String(format: "%.0f MB", cacheSizeGB * 1024)
        }
    }

    private var usagePercent: CGFloat {
        guard streamingCache.cacheSizeLimitBytes > 0 else { return 0 }
        let percent = CGFloat(streamingCache.currentCacheSize) / CGFloat(streamingCache.cacheSizeLimitBytes)
        return min(1.0, max(0, percent))
    }

    private var usageColor: Color {
        if usagePercent > 0.9 {
            return .red
        } else if usagePercent > 0.7 {
            return .orange
        } else {
            return .green
        }
    }

    // MARK: - Actions

    private func clearCache() {
        isClearing = true
        Task {
            await streamingCache.clearCache()
            await MainActor.run {
                isClearing = false
            }
        }
    }
}

#Preview {
    Form {
        Section {
            StreamingCacheSettingsView()
        } header: {
            Label("Streaming Cache", systemImage: "arrow.down.circle")
        }
    }
    .formStyle(.grouped)
    .frame(width: 450)
}
