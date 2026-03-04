import SwiftUI

struct DeviceSyncSettingsView: View {
    @ObservedObject var syncManager = DeviceSyncManager.shared
    @EnvironmentObject var libraryVM: LibraryViewModel

    @State private var profiles: [SyncProfile] = []
    @State private var showNewProfileSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Device Sync")
                        .font(.headline)

                    Text("Sync music to portable audio players")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if syncManager.isSyncing {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text(syncManager.progress.phase.rawValue)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            // Connected Volumes
            if !syncManager.connectedVolumes.isEmpty {
                HStack {
                    Image(systemName: "externaldrive.fill")
                        .foregroundColor(.green)
                    Text("\(syncManager.connectedVolumes.count) device(s) connected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else {
                HStack {
                    Image(systemName: "externaldrive")
                        .foregroundColor(.secondary)
                    Text("No removable devices connected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            // Profiles list
            if profiles.isEmpty {
                Text("No sync profiles configured")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            } else {
                List {
                    ForEach(profiles) { profile in
                        SyncProfileRow(profile: profile) {
                            Task { @MainActor in
                                await syncManager.sync(profile: profile)
                                refreshProfiles()
                            }
                        } onDelete: {
                            Task { @MainActor in
                                do {
                                    try await syncManager.deleteProfile(profile)
                                } catch {
                                    syncManager.error = "Failed to delete profile: \(error.localizedDescription)"
                                }
                                refreshProfiles()
                            }
                        }
                    }
                }
                .listStyle(.bordered)
                .frame(height: 150)
            }

            // Actions
            HStack {
                Button {
                    showNewProfileSheet = true
                } label: {
                    Label("New Profile", systemImage: "plus")
                }
                .disabled(syncManager.connectedVolumes.isEmpty)

                Spacer()

                Button {
                    syncManager.refreshConnectedVolumes()
                } label: {
                    Label("Refresh Devices", systemImage: "arrow.clockwise")
                }
            }

            if let error = syncManager.error {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .onAppear {
            refreshProfiles()
        }
        .sheet(isPresented: $showNewProfileSheet) {
            NewSyncProfileSheet(
                volumes: syncManager.connectedVolumes,
                playlists: libraryVM.playlists
            ) { name, volume, content, playlistIds, musicDirectory, format, generateM3U in
                Task { @MainActor in
                    do {
                        try await syncManager.createProfile(
                            name: name,
                            volumeURL: volume,
                            syncContent: content,
                            playlistIds: playlistIds,
                            musicDirectory: musicDirectory,
                            transcodeFormat: format,
                            generateM3U: generateM3U
                        )
                    } catch {
                        syncManager.error = "Failed to create profile: \(error.localizedDescription)"
                    }
                    refreshProfiles()
                }
            }
        }
    }

    private func refreshProfiles() {
        profiles = syncManager.getProfiles()
    }
}

struct SyncProfileRow: View {
    let profile: SyncProfile
    let onSync: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name)
                    .fontWeight(.medium)

                HStack(spacing: 8) {
                    Text(profile.syncContentType.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if profile.syncContentType == .playlist {
                        Text("\(profile.playlistIds.count) playlist(s)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Text("→ \(profile.musicDirectory)/")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text(profile.transcodeFormatType.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if let lastSync = profile.lastSyncAt {
                    Text("Last sync: \(lastSync, style: .relative) (\(profile.lastSyncSongCount) songs)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Button {
                onSync()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.plain)
            .help("Sync now")

            Button(role: .destructive) {
                onDelete()
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

struct NewSyncProfileSheet: View {
    let volumes: [URL]
    let playlists: [Playlist]
    let onSave: (String, URL, SyncContent, [String], String, TranscodeFormat, Bool) -> Void

    @Environment(\.dismiss) var dismiss

    @State private var name = ""
    @State private var selectedVolume: URL?
    @State private var syncContent: SyncContent = .playlist
    @State private var selectedPlaylistIds: Set<String> = []
    @State private var musicDirectory = "Music"
    @State private var transcodeFormat: TranscodeFormat = .original
    @State private var generateM3U = true

    var body: some View {
        VStack(spacing: 20) {
            Text("New Sync Profile")
                .font(.headline)

            Form {
                TextField("Profile Name", text: $name)

                Picker("Device", selection: $selectedVolume) {
                    Text("Select a device").tag(nil as URL?)
                    ForEach(volumes, id: \.self) { volume in
                        Text(volume.lastPathComponent).tag(volume as URL?)
                    }
                }

                TextField("Music Directory", text: $musicDirectory)
                    .help("Folder name on device where music will be stored")

                Picker("Sync Content", selection: $syncContent) {
                    ForEach(SyncContent.allCases, id: \.self) { content in
                        Text(content.displayName).tag(content)
                    }
                }

                if syncContent == .playlist {
                    Section {
                        Text("Select playlists to sync:")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(playlists) { playlist in
                                    Toggle(isOn: Binding(
                                        get: { selectedPlaylistIds.contains(playlist.id) },
                                        set: { isSelected in
                                            if isSelected {
                                                selectedPlaylistIds.insert(playlist.id)
                                            } else {
                                                selectedPlaylistIds.remove(playlist.id)
                                            }
                                        }
                                    )) {
                                        HStack {
                                            Text(playlist.name)
                                            if playlist.isSmart {
                                                Text("Smart")
                                                    .font(.caption2)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 2)
                                                    .background(.purple.opacity(0.2))
                                                    .cornerRadius(4)
                                            }
                                        }
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }
                        .frame(height: 150)
                    }
                }

                Picker("Format", selection: $transcodeFormat) {
                    ForEach(TranscodeFormat.allCases, id: \.self) { format in
                        Text(format.displayName).tag(format)
                    }
                }

                Toggle("Generate M3U Playlists", isOn: $generateM3U)
                    .help("Creates !PlaylistName.m3u files for each synced playlist")
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Create") {
                    if let volume = selectedVolume {
                        let playlistIdsToSave = syncContent == .playlist ? Array(selectedPlaylistIds) : []
                        onSave(name, volume, syncContent, playlistIdsToSave, musicDirectory, transcodeFormat, generateM3U)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || selectedVolume == nil || musicDirectory.trimmingCharacters(in: .whitespaces).isEmpty || (syncContent == .playlist && selectedPlaylistIds.isEmpty))
            }
        }
        .padding()
        .frame(width: 400, height: 500)
    }
}

#Preview {
    DeviceSyncSettingsView()
        .environmentObject(LibraryViewModel())
        .frame(width: 400)
}
