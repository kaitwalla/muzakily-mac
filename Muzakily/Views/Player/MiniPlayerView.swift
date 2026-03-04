import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var playerManager: PlayerManager

    var body: some View {
        VStack(spacing: 0) {
            // Progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.separatorColor))

                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width * CGFloat(playerVM.progress))
                }
            }
            .frame(height: 3)

            // Controls
            HStack(spacing: 16) {
                // Album art
                if let song = playerManager.currentSong {
                    albumArt(for: song)
                        .frame(width: 48, height: 48)
                        .cornerRadius(4)
                } else {
                    placeholderArt
                        .frame(width: 48, height: 48)
                        .cornerRadius(4)
                }

                // Song info
                if let song = playerManager.currentSong {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)

                        Text(song.displayArtist)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Not Playing")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // Time
                HStack(spacing: 4) {
                    Text(playerVM.currentTimeString)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                    Text("/")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(playerVM.durationString)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }

                // Controls
                HStack(spacing: 12) {
                    Button {
                        playerVM.playPrevious()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)

                    Button {
                        playerVM.togglePlayPause()
                    } label: {
                        Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)

                    Button {
                        playerVM.playNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                }

                // Volume
                HStack(spacing: 8) {
                    Image(systemName: volumeIcon)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 16)

                    Slider(
                        value: Binding(
                            get: { Double(playerManager.volume) },
                            set: { playerVM.setVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 80)
                }

                // Remote picker
                RemotePickerButton()

                // Expand button
                Button {
                    playerVM.showFullPlayer = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Material.bar)
        .onTapGesture(count: 2) {
            playerVM.showFullPlayer = true
        }
    }

    private var volumeIcon: String {
        let vol = playerManager.volume
        if vol == 0 {
            return "speaker.slash.fill"
        } else if vol < 0.33 {
            return "speaker.fill"
        } else if vol < 0.66 {
            return "speaker.wave.1.fill"
        } else {
            return "speaker.wave.2.fill"
        }
    }

    private func albumArt(for song: Song) -> some View {
        AsyncImage(url: song.albumCoverURL) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            default:
                placeholderArt
            }
        }
    }

    private var placeholderArt: some View {
        ZStack {
            Color(.controlBackgroundColor)
            Image(systemName: "music.note")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct MenuBarPlayerView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var playerManager: PlayerManager

    var body: some View {
        VStack(spacing: 12) {
            if !authManager.isAuthenticated {
                Text("Not signed in")
                    .foregroundColor(.secondary)
            } else if let song = playerManager.currentSong {
                // Song info
                VStack(spacing: 4) {
                    Text(song.title)
                        .font(.headline)
                        .lineLimit(1)

                    Text(song.displayArtist)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Divider()

                // Controls
                HStack(spacing: 20) {
                    Button {
                        playerManager.playPrevious()
                    } label: {
                        Image(systemName: "backward.fill")
                    }

                    Button {
                        playerManager.togglePlayPause()
                    } label: {
                        Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                    }

                    Button {
                        playerManager.playNext()
                    } label: {
                        Image(systemName: "forward.fill")
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text("Not playing")
                    .foregroundColor(.secondary)
            }

            Divider()

            Button("Quit Muzakily") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding()
        .frame(width: 250)
    }
}

#Preview {
    MiniPlayerView()
        .environmentObject(PlayerViewModel())
        .environmentObject(PlayerManager.shared)
        .frame(width: 800)
}
