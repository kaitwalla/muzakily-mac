import SwiftUI

struct RemotePickerView: View {
    @ObservedObject var remoteManager = RemoteControlManager.shared
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Text("Connect to a remote")
                    .font(.headline)

                Spacer()

                Button {
                    Task {
                        await remoteManager.loadRemotes()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Connection status
            if remoteManager.isConnected {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Connected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            } else {
                HStack {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(.orange)
                    Text("Connecting...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }

            // Remote list
            if remoteManager.remotes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No other remotes found")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding()
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(remoteManager.remotes) { remote in
                            RemoteRow(
                                remote: remote,
                                isActive: remoteManager.activePlaybackRemote?.id == remote.id,
                                isCurrentRemote: remote.id == remoteManager.currentRemoteId
                            ) {
                                Task {
                                    await remoteManager.playOnRemote(remote)
                                    // Only dismiss after playOnRemote completes
                                    // The activePlaybackRemote will be set if successful
                                    if remoteManager.activePlaybackRemote?.id == remote.id {
                                        dismiss()
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 200)
            }

            // This device
            if let currentId = remoteManager.currentRemoteId,
               let currentRemote = remoteManager.remotes.first(where: { $0.id == currentId }) {
                Divider()

                HStack {
                    Image(systemName: "laptopcomputer")
                        .foregroundColor(.accentColor)
                    VStack(alignment: .leading) {
                        Text("This Mac")
                            .font(.caption)
                            .fontWeight(.medium)
                        Text(currentRemote.name)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if remoteManager.activePlaybackRemote == nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.accentColor)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding()
        .frame(width: 280)
    }
}

struct RemoteRow: View {
    let remote: Remote
    let isActive: Bool
    let isCurrentRemote: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            HStack {
                Image(systemName: remote.type.icon)
                    .foregroundColor(isActive ? .accentColor : .secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text(remote.name)
                        .font(.subheadline)

                    if remote.isActive {
                        Text("Active")
                            .font(.caption2)
                            .foregroundColor(.green)
                    } else if let lastSeen = remote.lastSeenAt {
                        Text("Last seen: \(lastSeen)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                if isActive {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(isActive ? Color.accentColor.opacity(0.1) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
        .disabled(isCurrentRemote)
    }
}

struct RemotePickerButton: View {
    @ObservedObject var remoteManager = RemoteControlManager.shared
    @State private var showRemotePicker = false

    var body: some View {
        Button {
            showRemotePicker = true
        } label: {
            Image(systemName: remoteIcon)
                .font(.caption)
                .foregroundColor(remoteManager.activePlaybackRemote != nil ? .accentColor : .secondary)
        }
        .buttonStyle(.plain)
        .help("Connect to a remote")
        .popover(isPresented: $showRemotePicker) {
            RemotePickerView()
        }
    }

    private var remoteIcon: String {
        if let remote = remoteManager.activePlaybackRemote {
            return remote.type.icon
        }
        return "laptopcomputer.and.iphone"
    }
}

#Preview {
    RemotePickerView()
}
