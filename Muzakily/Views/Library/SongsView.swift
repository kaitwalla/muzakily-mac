import SwiftUI
import AppKit

struct SongsView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var authManager: AuthManager

    @State private var selectedSongs: Set<Song.ID> = []
    @State private var sortDescriptor = SongTableSortDescriptor(column: .title, ascending: true)
    @State private var displayedSongs: [Song] = []
    @State private var isInitialLoading = true
    @State private var metadataEditItem: MetadataEditItem?
    @State private var songsToDelete: [Song] = []
    @State private var showDeleteConfirmation = false

    /// Wrapper for sheet(item:) to ensure songs are captured correctly
    struct MetadataEditItem: Identifiable {
        let id = UUID()
        let songs: [Song]
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Songs")
                    .font(.title)
                    .fontWeight(.bold)

                if !libraryVM.songs.isEmpty {
                    Text("\(libraryVM.songs.count.formatted()) songs")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if libraryVM.isLoadingSongs || libraryVM.isSyncing {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.7)
                        if libraryVM.isSyncing {
                            Text(libraryVM.syncProgress?.description ?? "Syncing...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .padding()

            Divider()

            // Song list
            if isInitialLoading && libraryVM.songs.isEmpty {
                loadingState
            } else if libraryVM.songs.isEmpty && !libraryVM.isLoadingSongs && !libraryVM.isSyncing {
                emptyState
            } else {
                songTable
            }
        }
        .background(Color(.windowBackgroundColor))
        .task {
            if libraryVM.songs.isEmpty {
                await libraryVM.loadSongs()
            }
            isInitialLoading = false
        }
    }

    private var loadingState: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            if let progress = libraryVM.syncProgress, let total = progress.songsTotal, total > 0 {
                Text("Loading \(progress.songsLoaded) of \(total) songs...")
                    .font(.title3)
                    .foregroundColor(.secondary)
            } else {
                Text("Loading library...")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No songs found")
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var songTable: some View {
        SongTableView(
            songs: displayedSongs,
            selection: $selectedSongs,
            sortDescriptor: $sortDescriptor,
            onDoubleClick: { song in
                if let index = displayedSongs.firstIndex(where: { $0.id == song.id }) {
                    Task {
                        await playerVM.play(songs: displayedSongs, startingAt: index)
                    }
                }
            },
            onContextMenu: { songs in
                createContextMenu(for: songs)
            }
        )
        .onChange(of: sortDescriptor) { _, newDescriptor in
            sortDisplayedSongs(by: newDescriptor)
        }
        .onChange(of: libraryVM.songs) { oldSongs, newSongs in
            // Check if this is just a deletion
            let oldIdSet = Set(oldSongs.map { $0.id })
            let newIdSet = Set(newSongs.map { $0.id })
            let deletedIds = oldIdSet.subtracting(newIdSet)
            let addedIds = newIdSet.subtracting(oldIdSet)

            if !deletedIds.isEmpty && addedIds.isEmpty {
                // Pure deletion - just remove from displayedSongs, preserving order
                displayedSongs.removeAll { deletedIds.contains($0.id) }
            } else {
                // Other changes - re-sort
                sortDisplayedSongs(by: sortDescriptor, songs: newSongs)
            }
        }
        .onAppear {
            if displayedSongs.isEmpty {
                displayedSongs = libraryVM.songs
            }
        }
        .sheet(item: $metadataEditItem) { item in
            SongMetadataEditor(songs: item.songs)
                .environmentObject(libraryVM)
        }
        .confirmationDialog(
            songsToDelete.count == 1
                ? "Delete \"\(songsToDelete.first?.title ?? "song")\"?"
                : "Delete \(songsToDelete.count) songs?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                let songIds = songsToDelete.map { $0.id }
                Task {
                    _ = await libraryVM.deleteSongs(songIds)
                }
            }
            Button("Cancel", role: .cancel) {
                songsToDelete = []
            }
        } message: {
            if songsToDelete.count == 1 {
                Text("This will permanently delete the song from the library. This action cannot be undone.")
            } else {
                Text("This will permanently delete these songs from the library. This action cannot be undone.")
            }
        }
    }

    private func createContextMenu(for songs: [Song]) -> NSMenu? {
        guard !songs.isEmpty else { return nil }

        let menu = NSMenu()
        let handler = ContextMenuHandler(
            songs: songs,
            playerVM: playerVM,
            libraryVM: libraryVM,
            onEditMetadata: { [self] songs in
                metadataEditItem = MetadataEditItem(songs: songs)
            },
            onDeleteSongs: { [self] songs in
                songsToDelete = songs
                showDeleteConfirmation = true
            }
        )

        // Keep handler alive during menu interaction
        objc_setAssociatedObject(menu, "handler", handler, .OBJC_ASSOCIATION_RETAIN)

        menu.addItem(handler.createMenuItem(title: "Play", action: #selector(ContextMenuHandler.play)))
        menu.addItem(handler.createMenuItem(title: "Play Next", action: #selector(ContextMenuHandler.playNext)))
        menu.addItem(handler.createMenuItem(title: "Add to Queue", action: #selector(ContextMenuHandler.addToQueue)))

        menu.addItem(NSMenuItem.separator())

        if songs.count == 1, let song = songs.first {
            let favoriteTitle = song.isFavorite ? "Remove from Favorites" : "Add to Favorites"
            menu.addItem(handler.createMenuItem(title: favoriteTitle, action: #selector(ContextMenuHandler.toggleFavorite)))

            let downloadManager = DownloadManager.shared
            if downloadManager.isDownloaded(songId: song.id) {
                menu.addItem(handler.createMenuItem(title: "Remove Download", action: #selector(ContextMenuHandler.removeDownload)))
            } else {
                menu.addItem(handler.createMenuItem(title: "Download", action: #selector(ContextMenuHandler.download)))
            }
        } else {
            menu.addItem(handler.createMenuItem(title: "Download All", action: #selector(ContextMenuHandler.downloadAll)))
        }

        menu.addItem(NSMenuItem.separator())

        let playlistMenu = NSMenu()
        for (index, playlist) in libraryVM.playlists.filter({ !$0.isSmart }).enumerated() {
            let item = NSMenuItem(title: playlist.name, action: #selector(ContextMenuHandler.addToPlaylist(_:)), keyEquivalent: "")
            item.target = handler
            item.tag = index
            item.representedObject = playlist.id
            playlistMenu.addItem(item)
        }
        let addToPlaylistItem = NSMenuItem(title: "Add to Playlist", action: nil, keyEquivalent: "")
        addToPlaylistItem.submenu = playlistMenu
        menu.addItem(addToPlaylistItem)

        if authManager.currentUser?.isAdmin ?? false {
            menu.addItem(NSMenuItem.separator())

            let editTitle = songs.count == 1 ? "Edit Metadata..." : "Edit \(songs.count) Songs..."
            menu.addItem(handler.createMenuItem(title: editTitle, action: #selector(ContextMenuHandler.editMetadata)))

            let deleteTitle = songs.count == 1 ? "Delete Song..." : "Delete \(songs.count) Songs..."
            menu.addItem(handler.createMenuItem(title: deleteTitle, action: #selector(ContextMenuHandler.deleteSongs)))
        }

        return menu
    }

    private func sortDisplayedSongs(by descriptor: SongTableSortDescriptor, songs: [Song]? = nil) {
        let songsToSort = songs ?? libraryVM.songs
        let ascending = descriptor.ascending

        let sorted: [Song]
        switch descriptor.column {
        case .title:
            let keyed = songsToSort.map { ($0, $0.title.lowercased()) }
            sorted = ascending
                ? keyed.sorted { $0.1 < $1.1 }.map { $0.0 }
                : keyed.sorted { $0.1 > $1.1 }.map { $0.0 }
        case .artist:
            let keyed = songsToSort.map { ($0, $0.displayArtist.lowercased()) }
            sorted = ascending
                ? keyed.sorted { $0.1 < $1.1 }.map { $0.0 }
                : keyed.sorted { $0.1 > $1.1 }.map { $0.0 }
        case .album:
            let keyed = songsToSort.map { ($0, $0.displayAlbum.lowercased()) }
            sorted = ascending
                ? keyed.sorted { $0.1 < $1.1 }.map { $0.0 }
                : keyed.sorted { $0.1 > $1.1 }.map { $0.0 }
        case .favorite:
            sorted = ascending
                ? songsToSort.sorted { !$0.isFavorite && $1.isFavorite }
                : songsToSort.sorted { $0.isFavorite && !$1.isFavorite }
        case .duration:
            sorted = ascending
                ? songsToSort.sorted { $0.length < $1.length }
                : songsToSort.sorted { $0.length > $1.length }
        case .plays:
            sorted = ascending
                ? songsToSort.sorted { $0.playCount < $1.playCount }
                : songsToSort.sorted { $0.playCount > $1.playCount }
        }

        displayedSongs = sorted
    }
}

struct SongTitleCell: View {
    let song: Song
    @ObservedObject var playerManager = PlayerManager.shared

    var isPlaying: Bool {
        playerManager.currentSong?.id == song.id
    }

    var body: some View {
        HStack(spacing: 8) {
            if isPlaying {
                Image(systemName: playerManager.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                    .foregroundColor(.accentColor)
                    .font(.caption)
            }

            Text(song.title)
                .lineLimit(1)
        }
    }
}

struct DownloadStatusCell: View {
    let songId: String
    @ObservedObject var downloadManager = DownloadManager.shared

    var body: some View {
        Group {
            if let activeDownload = downloadManager.activeDownloads[songId] {
                switch activeDownload.state {
                case .downloading(let progress):
                    ProgressView(value: progress)
                        .progressViewStyle(.circular)
                        .scaleEffect(0.5)
                        .frame(width: 16, height: 16)
                case .completed:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.caption)
                case .failed:
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(.red)
                        .font(.caption)
                case .idle:
                    EmptyView()
                }
            } else if downloadManager.isDownloaded(songId: songId) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
        }
    }
}

struct SongContextMenu: View {
    let songs: [Song]
    var onEditMetadata: (() -> Void)?  // nil = don't show edit option (non-admin)
    var onDelete: (() -> Void)?  // nil = don't show delete option (non-admin)
    @EnvironmentObject var playerVM: PlayerViewModel
    @EnvironmentObject var libraryVM: LibraryViewModel
    @ObservedObject var downloadManager = DownloadManager.shared

    var body: some View {
        Button("Play") {
            if let first = songs.first,
               let index = libraryVM.songs.firstIndex(of: first) {
                Task {
                    await playerVM.play(songs: libraryVM.songs, startingAt: index)
                }
            }
        }

        Button("Play Next") {
            songs.forEach { playerVM.playNextInQueue($0) }
        }

        Button("Add to Queue") {
            songs.forEach { playerVM.addToQueue($0) }
        }

        Divider()

        if songs.count == 1, let song = songs.first {
            Button(song.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                Task {
                    await libraryVM.toggleFavorite(song)
                }
            }

            // Download option
            if downloadManager.isDownloaded(songId: song.id) {
                Button("Remove Download", role: .destructive) {
                    Task {
                        await downloadManager.deleteDownload(songId: song.id)
                    }
                }
            } else {
                Button("Download") {
                    Task {
                        await downloadManager.download(song: song)
                    }
                }
            }
        } else {
            // Multiple songs selected - serialize downloads and skip already-downloaded
            Button("Download All") {
                let songsToDownload = songs.filter { !downloadManager.isDownloaded(songId: $0.id) }
                Task {
                    for song in songsToDownload {
                        await downloadManager.download(song: song)
                    }
                }
            }
        }

        Divider()

        Menu("Add to Playlist") {
            ForEach(libraryVM.playlists.filter { !$0.isSmart }) { playlist in
                Button(playlist.name) {
                    Task {
                        await libraryVM.addSongsToPlaylist(
                            playlist.id,
                            songIds: songs.map { $0.id }
                        )
                    }
                }
            }
        }

        // Edit Metadata (admin only)
        if let onEditMetadata = onEditMetadata {
            Divider()

            Button(songs.count == 1 ? "Edit Metadata..." : "Edit \(songs.count) Songs...") {
                onEditMetadata()
            }
        }

        // Delete (admin only)
        if let onDelete = onDelete {
            Divider()

            Button(songs.count == 1 ? "Delete Song..." : "Delete \(songs.count) Songs...", role: .destructive) {
                onDelete()
            }
        }
    }
}

#Preview {
    SongsView()
        .environmentObject(LibraryViewModel())
        .environmentObject(PlayerViewModel())
        .environmentObject(PlayerManager.shared)
        .environmentObject(AuthManager.shared)
}
