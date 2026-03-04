import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerManager: PlayerManager

    @Binding var selectedSection: SidebarSection?
    @Binding var selectedPlaylist: Playlist?
    @Binding var selectedTag: Tag?

    @State private var showNewPlaylistSheet = false
    @State private var showSmartPlaylistEditor = false
    @State private var showLogoutConfirmation = false
    @State private var showSettings = false
    @State private var tagsExpanded = false
    @State private var editingPlaylistId: String?
    @State private var editingPlaylistName: String = ""
    @State private var playlistToEdit: Playlist?

    var body: some View {
        List(selection: $selectedSection) {
            // Library Section
            Section("Library") {
                ForEach(SidebarSection.librarySections) { section in
                    NavigationLink(value: section) {
                        Label(section.rawValue, systemImage: section.icon)
                    }
                    .tag(section)
                }

                // Downloads (separate from library sections)
                NavigationLink(value: SidebarSection.downloads) {
                    Label("Downloads", systemImage: "arrow.down.circle")
                }
                .tag(SidebarSection.downloads)

                // Upload (admin only)
                if authManager.currentUser?.isAdmin ?? false {
                    NavigationLink(value: SidebarSection.upload) {
                        Label("Upload", systemImage: "arrow.up.circle")
                    }
                    .tag(SidebarSection.upload)
                }
            }

            // Playlists Section
            Section {
                ForEach(libraryVM.playlists) { playlist in
                    PlaylistSidebarRow(
                        playlist: playlist,
                        isEditing: editingPlaylistId == playlist.id,
                        editingName: $editingPlaylistName,
                        onSelect: {
                            selectedSection = nil
                            selectedTag = nil
                            selectedPlaylist = playlist
                        },
                        onStartRename: {
                            editingPlaylistName = playlist.name
                            editingPlaylistId = playlist.id
                        },
                        onCommitRename: {
                            guard !editingPlaylistName.isEmpty else {
                                editingPlaylistId = nil
                                return
                            }
                            Task {
                                _ = await libraryVM.updatePlaylist(playlist.id, name: editingPlaylistName)
                                editingPlaylistId = nil
                            }
                        },
                        onCancelRename: {
                            editingPlaylistId = nil
                        },
                        onEdit: {
                            playlistToEdit = playlist
                        },
                        onDelete: {
                            Task {
                                await libraryVM.deletePlaylist(playlist.id)
                            }
                        }
                    )
                }
            } header: {
                HStack {
                    Text("Playlists")
                    Spacer()
                    Button {
                        showNewPlaylistSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.plain)
                }
            }

            // Tags Section
            if !libraryVM.tags.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $tagsExpanded) {
                        ForEach(libraryVM.tags) { tag in
                            Button {
                                selectedSection = nil
                                selectedPlaylist = nil
                                selectedTag = tag
                            } label: {
                                Label(tag.name, systemImage: "tag")
                            }
                            .buttonStyle(.plain)
                        }
                    } label: {
                        Text("Tags")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top) {
            VStack(spacing: 0) {
                Image("Logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .padding(.horizontal)
                    .padding(.vertical, 12)

                if libraryVM.isSyncing {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text(libraryVM.syncProgress?.description ?? "Syncing...")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal)
                }

                if libraryVM.isSyncing, let progress = libraryVM.syncProgress,
                   let total = progress.songsTotal, total > 0 {
                    ProgressView(value: Double(progress.songsLoaded), total: Double(total))
                        .progressViewStyle(.linear)
                        .padding(.horizontal)
                } else if libraryVM.isSyncing {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .padding(.horizontal)
                }
            }
            .background(.bar)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                if let user = authManager.currentUser {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.name)
                            .font(.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Text(user.email)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Settings")

                Button {
                    showLogoutConfirmation = true
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Sign Out")
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .sheet(isPresented: $showNewPlaylistSheet) {
            NewPlaylistSheet(showSmartEditor: $showSmartPlaylistEditor)
                .environmentObject(libraryVM)
        }
        .sheet(isPresented: $showSmartPlaylistEditor) {
            SmartPlaylistEditor()
                .environmentObject(libraryVM)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(authManager)
                .environmentObject(playerManager)
        }
        .sheet(item: $playlistToEdit) { playlist in
            if playlist.isSmart {
                SmartPlaylistEditor(playlist: playlist)
                    .environmentObject(libraryVM)
            } else {
                EditPlaylistSheet(playlist: playlist)
                    .environmentObject(libraryVM)
            }
        }
        .confirmationDialog(
            "Are you sure you want to sign out?",
            isPresented: $showLogoutConfirmation,
            titleVisibility: .visible
        ) {
            Button("Sign Out", role: .destructive) {
                Task {
                    await authManager.logout()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: selectedSection) { _, newValue in
            if newValue != nil {
                selectedPlaylist = nil
                selectedTag = nil
            }
        }
    }
}

struct NewPlaylistSheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel
    @Binding var showSmartEditor: Bool

    @State private var name = ""
    @State private var description = ""
    @State private var isSmart = false
    @State private var isCreating = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 20) {
            Text("New Playlist")
                .font(.headline)

            TextField("Playlist Name", text: $name)
                .textFieldStyle(.roundedBorder)

            TextField("Description (optional)", text: $description)
                .textFieldStyle(.roundedBorder)

            Toggle("Smart Playlist", isOn: $isSmart)
                .onChange(of: isSmart) { _, newValue in
                    if newValue {
                        // Dismiss this sheet and open smart editor
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showSmartEditor = true
                        }
                    }
                }

            if let error = error {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(isCreating)

                Spacer()

                Button("Create") {
                    isCreating = true
                    Task {
                        let result = await libraryVM.createPlaylist(
                            name: name,
                            description: description.isEmpty ? nil : description,
                            isSmart: false
                        )
                        if result != nil {
                            dismiss()
                        } else {
                            error = "Failed to create playlist"
                            isCreating = false
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || isCreating)
            }
        }
        .padding()
        .frame(width: 300)
    }
}

struct PlaylistSidebarRow: View {
    let playlist: Playlist
    let isEditing: Bool
    @Binding var editingName: String
    let onSelect: () -> Void
    let onStartRename: () -> Void
    let onCommitRename: () -> Void
    let onCancelRename: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @FocusState private var isFocused: Bool

    private var iconName: String {
        playlist.isSmart ? "bolt.fill" : "music.note.list"
    }

    var body: some View {
        if isEditing {
            Label {
                TextField("Name", text: $editingName)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onSubmit {
                        onCommitRename()
                    }
                    .onExitCommand {
                        onCancelRename()
                    }
            } icon: {
                Image(systemName: iconName)
            }
            .onAppear {
                isFocused = true
            }
        } else {
            Button {
                onSelect()
            } label: {
                Label {
                    Text(playlist.name)
                } icon: {
                    Image(systemName: iconName)
                }
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Rename") {
                    onStartRename()
                }

                Button(playlist.isSmart ? "Edit Rules..." : "Edit Details...") {
                    onEdit()
                }

                Divider()

                Button("Delete", role: .destructive) {
                    onDelete()
                }
            }
        }
    }
}

struct EditPlaylistSheet: View {
    let playlist: Playlist
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel

    @State private var name: String = ""
    @State private var description: String = ""
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 20) {
            Text("Edit Playlist")
                .font(.headline)

            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)

            TextField("Description (optional)", text: $description)
                .textFieldStyle(.roundedBorder)

            if let error = error {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(isSaving)

                Spacer()

                Button("Save") {
                    isSaving = true
                    Task {
                        let result = await libraryVM.updatePlaylist(
                            playlist.id,
                            name: name,
                            description: description.isEmpty ? nil : description
                        )
                        if result != nil {
                            dismiss()
                        } else {
                            error = "Failed to save changes"
                            isSaving = false
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || isSaving)
            }
        }
        .padding()
        .frame(width: 300)
        .onAppear {
            name = playlist.name
            description = playlist.description ?? ""
        }
    }
}

#Preview {
    SidebarView(
        selectedSection: .constant(.songs),
        selectedPlaylist: .constant(nil),
        selectedTag: .constant(nil)
    )
    .environmentObject(AuthManager.shared)
    .environmentObject(LibraryViewModel())
    .environmentObject(PlayerManager.shared)
}
