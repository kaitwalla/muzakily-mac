import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var libraryVM: LibraryViewModel

    @Binding var selectedSection: SidebarSection?
    @Binding var selectedPlaylist: Playlist?
    @Binding var selectedTag: Tag?

    @State private var showNewPlaylistSheet = false
    @State private var showLogoutConfirmation = false
    @State private var showSettings = false

    var body: some View {
        List(selection: $selectedSection) {
            // Library Section
            Section("Library") {
                ForEach(SidebarSection.allCases) { section in
                    NavigationLink(value: section) {
                        Label(section.rawValue, systemImage: section.icon)
                    }
                    .tag(section)
                }
            }

            // Playlists Section
            Section {
                ForEach(libraryVM.playlists) { playlist in
                    Button {
                        selectedSection = nil
                        selectedTag = nil
                        selectedPlaylist = playlist
                    } label: {
                        Label {
                            Text(playlist.name)
                        } icon: {
                            Image(systemName: playlist.isSmart ? "gearshape" : "music.note.list")
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            Task {
                                await libraryVM.deletePlaylist(playlist.id)
                            }
                        }
                    }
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
                Section("Tags") {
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
                }
            }

            // Account Section
            Section {
                if let user = authManager.currentUser {
                    HStack {
                        Image(systemName: "person.circle.fill")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        VStack(alignment: .leading) {
                            Text(user.name)
                                .font(.caption)
                                .fontWeight(.medium)
                            Text(user.email)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Button {
                    showSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }

                Button(role: .destructive) {
                    showLogoutConfirmation = true
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } header: {
                Text("Account")
            }
        }
        .listStyle(.sidebar)
        .sheet(isPresented: $showNewPlaylistSheet) {
            NewPlaylistSheet()
                .environmentObject(libraryVM)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(authManager)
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
                            isSmart: isSmart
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

#Preview {
    SidebarView(
        selectedSection: .constant(.songs),
        selectedPlaylist: .constant(nil),
        selectedTag: .constant(nil)
    )
    .environmentObject(AuthManager.shared)
    .environmentObject(LibraryViewModel())
}
