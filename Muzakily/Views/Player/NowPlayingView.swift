import SwiftUI

struct NowPlayingView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var playerManager: PlayerManager

    var body: some View {
        VStack(spacing: 0) {
            // Close button
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.title2)
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding()

            Spacer()

            // Album art
            if let song = playerManager.currentSong {
                albumArt(for: song)
                    .frame(width: 300, height: 300)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
            } else {
                placeholderArt
                    .frame(width: 300, height: 300)
            }

            Spacer()
                .frame(height: 40)

            // Song info
            if let song = playerManager.currentSong {
                VStack(spacing: 8) {
                    Text(song.title)
                        .font(.title2)
                        .fontWeight(.semibold)
                        .lineLimit(1)

                    Text(song.displayArtist)
                        .font(.title3)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Text(song.displayAlbum)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()
                .frame(height: 40)

            // Progress bar
            VStack(spacing: 4) {
                ProgressSlider(
                    value: Binding(
                        get: { playerVM.progress },
                        set: { playerVM.seekToPercent($0) }
                    )
                )

                HStack {
                    Text(playerVM.currentTimeString)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()

                    Spacer()

                    Text(playerVM.durationString)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 40)

            Spacer()
                .frame(height: 30)

            // Controls
            HStack(spacing: 40) {
                // Shuffle
                Button {
                    playerVM.toggleShuffle()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.title3)
                        .foregroundColor(playerVM.isShuffle ? .accentColor : .primary)
                }
                .buttonStyle(.plain)

                // Previous
                Button {
                    playerVM.playPrevious()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.title)
                }
                .buttonStyle(.plain)

                // Play/Pause
                Button {
                    playerVM.togglePlayPause()
                } label: {
                    Image(systemName: playerManager.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 64))
                }
                .buttonStyle(.plain)

                // Next
                Button {
                    playerVM.playNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.title)
                }
                .buttonStyle(.plain)

                // Repeat
                Button {
                    playerVM.toggleRepeat()
                } label: {
                    Image(systemName: playerVM.repeatMode.iconName)
                        .font(.title3)
                        .foregroundColor(playerVM.repeatMode.isActive ? .accentColor : .primary)
                }
                .buttonStyle(.plain)
            }

            Spacer()
                .frame(height: 30)

            // Volume and Remote Picker
            HStack(spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.fill")
                        .foregroundColor(.secondary)

                    Slider(
                        value: Binding(
                            get: { Double(playerManager.volume) },
                            set: { playerVM.setVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 200)

                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundColor(.secondary)
                }

                RemotePickerButton()
            }

            Spacer()
        }
        .frame(width: 500, height: 700)
        .background(Color(.windowBackgroundColor))
    }

    private func albumArt(for song: Song) -> some View {
        AsyncImage(url: song.albumCoverURL) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            default:
                placeholderArt
            }
        }
    }

    private var placeholderArt: some View {
        ZStack {
            LinearGradient(
                colors: [Color.blue.opacity(0.3), Color.purple.opacity(0.3)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.system(size: 80))
                .foregroundColor(.white.opacity(0.5))
        }
    }
}

struct ProgressSlider: View {
    @Binding var value: Double
    @State private var isDragging = false
    @State private var dragValue: Double = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Track
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(.separatorColor))
                    .frame(height: 4)

                // Progress
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor)
                    .frame(width: geometry.size.width * CGFloat(isDragging ? dragValue : value), height: 4)

                // Thumb (visible when dragging)
                if isDragging {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 12, height: 12)
                        .offset(x: geometry.size.width * CGFloat(dragValue) - 6)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let newValue = max(0, min(1, gesture.location.x / geometry.size.width))
                        dragValue = newValue
                    }
                    .onEnded { _ in
                        value = dragValue
                        isDragging = false
                    }
            )
        }
        .frame(height: 20)
    }
}

#Preview {
    NowPlayingView()
        .environmentObject(PlayerViewModel())
        .environmentObject(PlayerManager.shared)
}
