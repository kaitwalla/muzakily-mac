import SwiftUI

struct LocalLibrarySettingsView: View {
    @ObservedObject var localLibraryManager = LocalLibraryManager.shared
    @EnvironmentObject var libraryViewModel: LibraryViewModel

    @State private var folders: [LocalLibraryFolder] = []
    @State private var showFolderPicker = false
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Local Library")
                        .font(.headline)

                    Text("Add folders containing your local music files")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if localLibraryManager.isScanning {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Scanning... \(localLibraryManager.scannedCount) files (\(localLibraryManager.matchedCount) matched)")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Button("Cancel") {
                            localLibraryManager.cancelScan()
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.red)
                    }
                }
            }

            // Stats
            HStack(spacing: 20) {
                StatItem(title: "Folders", value: "\(folders.count)")
                StatItem(title: "Matched Songs", value: "\(localLibraryManager.getMatchedLocalSongsCount())")
            }

            // Matching mode picker
            Picker("Matching Mode", selection: $localLibraryManager.matchingMode) {
                ForEach(LocalLibraryManager.MatchingMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .help("Filename matching is fast but requires filenames to match song titles. Metadata matching reads ID3 tags from each file (slower).")

            Divider()

            // Folder list
            if folders.isEmpty {
                Text("No folders added yet")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            } else {
                List {
                    ForEach(folders, id: \.path) { folder in
                        FolderRow(folder: folder) {
                            Task {
                                // Cancel any running scan first
                                if localLibraryManager.isScanning {
                                    localLibraryManager.cancelScan()
                                }
                                do {
                                    try await localLibraryManager.removeFolder(path: folder.path)
                                } catch {
                                    self.error = "Failed to remove folder: \(error.localizedDescription)"
                                }
                                refreshFolders()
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
                    showFolderPicker = true
                } label: {
                    Label("Add Folder", systemImage: "plus")
                }

                Spacer()

                Button {
                    Task {
                        // Prepare lookup from cached library before scanning
                        localLibraryManager.prepareSongLookup(from: libraryViewModel.songs)
                        await localLibraryManager.scanAllFolders()
                        refreshFolders()
                    }
                } label: {
                    Label("Rescan All", systemImage: "arrow.clockwise")
                }
                .disabled(folders.isEmpty || localLibraryManager.isScanning)
            }

            if let error = error {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .onAppear {
            refreshFolders()
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    // Must start accessing security-scoped resource from fileImporter
                    guard url.startAccessingSecurityScopedResource() else {
                        self.error = "Could not access folder. Check permissions in System Settings > Privacy & Security > Files and Folders."
                        return
                    }

                    Task {
                        defer { url.stopAccessingSecurityScopedResource() }
                        do {
                            // Prepare lookup from cached library before scanning
                            localLibraryManager.prepareSongLookup(from: libraryViewModel.songs)
                            try await localLibraryManager.addFolder(url: url)
                            refreshFolders()
                        } catch {
                            self.error = "Failed to add folder: \(error.localizedDescription)"
                            print("Add folder error: \(error)")
                        }
                    }
                }
            case .failure(let error):
                self.error = "Could not select folder: \(error.localizedDescription)"
            }
        }
    }

    private func refreshFolders() {
        folders = localLibraryManager.getFolders()
        print("View refreshed folders: \(folders.count) - paths: \(folders.map { $0.path })")
    }
}

struct StatItem: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2)
                .fontWeight(.semibold)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct FolderRow: View {
    let folder: LocalLibraryFolder
    let onDelete: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "folder.fill")
                .foregroundColor(.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(folder.path.components(separatedBy: "/").last ?? folder.path)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text("\(folder.songCount) songs")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if let lastScan = folder.lastScanAt {
                        Text("Last scan: \(lastScan, style: .relative)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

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

#Preview {
    LocalLibrarySettingsView()
        .environmentObject(LibraryViewModel())
        .frame(width: 400)
}
