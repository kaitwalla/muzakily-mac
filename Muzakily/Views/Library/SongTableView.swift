import SwiftUI
import AppKit

// MARK: - Sort Configuration

enum SongSortColumn: String {
    case title, artist, album, favorite, duration, plays
}

struct SongTableSortDescriptor: Equatable {
    let column: SongSortColumn
    let ascending: Bool
}

// MARK: - NSViewRepresentable Wrapper

struct SongTableView: NSViewRepresentable {
    let songs: [Song]
    @Binding var selection: Set<Song.ID>
    @Binding var sortDescriptor: SongTableSortDescriptor

    var onDoubleClick: ((Song) -> Void)?
    var onContextMenu: (([Song]) -> NSMenu?)?

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let tableView = ContextMenuTableView()
        tableView.style = .inset
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnReordering = true
        tableView.rowHeight = 24
        tableView.intercellSpacing = NSSize(width: 10, height: 2)

        // Create columns
        let titleColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("title"))
        titleColumn.title = "Title"
        titleColumn.minWidth = 200
        titleColumn.width = 300
        titleColumn.sortDescriptorPrototype = NSSortDescriptor(key: "title", ascending: true)
        tableView.addTableColumn(titleColumn)

        let artistColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("artist"))
        artistColumn.title = "Artist"
        artistColumn.minWidth = 120
        artistColumn.width = 180
        artistColumn.sortDescriptorPrototype = NSSortDescriptor(key: "artist", ascending: true)
        tableView.addTableColumn(artistColumn)

        let albumColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("album"))
        albumColumn.title = "Album"
        albumColumn.minWidth = 120
        albumColumn.width = 180
        albumColumn.sortDescriptorPrototype = NSSortDescriptor(key: "album", ascending: true)
        tableView.addTableColumn(albumColumn)

        let favoriteColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("favorite"))
        favoriteColumn.title = "❤️"
        favoriteColumn.width = 30
        favoriteColumn.minWidth = 30
        favoriteColumn.maxWidth = 30
        tableView.addTableColumn(favoriteColumn)

        let downloadColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("download"))
        downloadColumn.title = "☁️"
        downloadColumn.width = 30
        downloadColumn.minWidth = 30
        downloadColumn.maxWidth = 30
        tableView.addTableColumn(downloadColumn)

        let durationColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("duration"))
        durationColumn.title = "Time"
        durationColumn.width = 60
        durationColumn.minWidth = 50
        durationColumn.maxWidth = 80
        durationColumn.sortDescriptorPrototype = NSSortDescriptor(key: "duration", ascending: true)
        tableView.addTableColumn(durationColumn)

        let playsColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("plays"))
        playsColumn.title = "Plays"
        playsColumn.width = 50
        playsColumn.minWidth = 40
        playsColumn.maxWidth = 70
        playsColumn.sortDescriptorPrototype = NSSortDescriptor(key: "plays", ascending: false)
        tableView.addTableColumn(playsColumn)

        tableView.delegate = context.coordinator
        tableView.dataSource = context.coordinator

        tableView.target = context.coordinator
        tableView.doubleAction = #selector(Coordinator.doubleClickAction(_:))

        // Set initial sort indicator
        updateSortIndicator(tableView: tableView, sortDescriptor: sortDescriptor)

        scrollView.documentView = tableView

        context.coordinator.tableView = tableView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let tableView = scrollView.documentView as? NSTableView else { return }

        let oldSongs = context.coordinator.songs
        let oldSelection = context.coordinator.currentSelection

        context.coordinator.songs = songs
        context.coordinator.currentSelection = selection
        context.coordinator.onDoubleClick = onDoubleClick
        context.coordinator.onContextMenu = onContextMenu
        context.coordinator.sortDescriptor = sortDescriptor

        // Update sort indicator
        updateSortIndicator(tableView: tableView, sortDescriptor: sortDescriptor)

        // Check if data changed
        let oldIds = oldSongs.map { $0.id }
        let newIds = songs.map { $0.id }

        if oldIds != newIds {
            // Check if this is just a deletion (all new IDs exist in old IDs, in same order)
            let oldIdSet = Set(oldIds)
            let newIdSet = Set(newIds)
            let deletedIds = oldIdSet.subtracting(newIdSet)
            let addedIds = newIdSet.subtracting(oldIdSet)

            if !deletedIds.isEmpty && addedIds.isEmpty {
                // Pure deletion - remove rows incrementally to preserve scroll position
                var indexesToRemove = IndexSet()
                for (index, song) in oldSongs.enumerated() {
                    if deletedIds.contains(song.id) {
                        indexesToRemove.insert(index)
                    }
                }
                tableView.removeRows(at: indexesToRemove, withAnimation: .effectFade)
            } else {
                // Other changes (additions, reordering) - full reload
                tableView.reloadData()
            }
        }

        // Update selection if changed externally
        if oldSelection != selection {
            let indexSet = NSMutableIndexSet()
            for (index, song) in songs.enumerated() {
                if selection.contains(song.id) {
                    indexSet.add(index)
                }
            }
            tableView.selectRowIndexes(indexSet as IndexSet, byExtendingSelection: false)
        }
    }

    private func updateSortIndicator(tableView: NSTableView, sortDescriptor: SongTableSortDescriptor) {
        let columnId: String
        switch sortDescriptor.column {
        case .title: columnId = "title"
        case .artist: columnId = "artist"
        case .album: columnId = "album"
        case .favorite: columnId = "favorite"
        case .duration: columnId = "duration"
        case .plays: columnId = "plays"
        }

        for column in tableView.tableColumns {
            if column.identifier.rawValue == columnId {
                tableView.setIndicatorImage(
                    NSImage(systemSymbolName: sortDescriptor.ascending ? "chevron.up" : "chevron.down", accessibilityDescription: nil),
                    in: column
                )
                tableView.highlightedTableColumn = column
            } else {
                tableView.setIndicatorImage(nil, in: column)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(songs: songs, selection: $selection, sortDescriptor: $sortDescriptor, onDoubleClick: onDoubleClick, onContextMenu: onContextMenu)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
        var songs: [Song]
        var selectionBinding: Binding<Set<Song.ID>>
        var sortDescriptorBinding: Binding<SongTableSortDescriptor>
        var currentSelection: Set<Song.ID>
        var onDoubleClick: ((Song) -> Void)?
        var onContextMenu: (([Song]) -> NSMenu?)?
        var sortDescriptor: SongTableSortDescriptor
        weak var tableView: NSTableView?

        private let downloadManager = DownloadManager.shared
        private let playerManager = PlayerManager.shared

        init(songs: [Song], selection: Binding<Set<Song.ID>>, sortDescriptor: Binding<SongTableSortDescriptor>, onDoubleClick: ((Song) -> Void)?, onContextMenu: (([Song]) -> NSMenu?)?) {
            self.songs = songs
            self.selectionBinding = selection
            self.sortDescriptorBinding = sortDescriptor
            self.currentSelection = selection.wrappedValue
            self.onDoubleClick = onDoubleClick
            self.onContextMenu = onContextMenu
            self.sortDescriptor = sortDescriptor.wrappedValue
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            songs.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let column = tableColumn, row < songs.count else { return nil }

            let song = songs[row]
            let identifier = column.identifier

            let cellView: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
                cellView = reused
            } else {
                cellView = NSTableCellView()
                cellView.identifier = identifier

                let textField = NSTextField(labelWithString: "")
                textField.translatesAutoresizingMaskIntoConstraints = false
                textField.lineBreakMode = .byTruncatingTail
                textField.cell?.truncatesLastVisibleLine = true
                cellView.addSubview(textField)
                cellView.textField = textField

                NSLayoutConstraint.activate([
                    textField.leadingAnchor.constraint(equalTo: cellView.leadingAnchor, constant: 2),
                    textField.trailingAnchor.constraint(equalTo: cellView.trailingAnchor, constant: -2),
                    textField.centerYAnchor.constraint(equalTo: cellView.centerYAnchor)
                ])
            }

            let textField = cellView.textField
            textField?.font = .systemFont(ofSize: 12)

            switch identifier.rawValue {
            case "title":
                let isPlaying = playerManager.currentSong?.id == song.id
                if isPlaying {
                    let icon = playerManager.isPlaying ? "🔊 " : "🔈 "
                    textField?.stringValue = icon + song.title
                    textField?.textColor = .controlAccentColor
                } else {
                    textField?.stringValue = song.title
                    textField?.textColor = .labelColor
                }

            case "artist":
                textField?.stringValue = song.displayArtist
                textField?.textColor = .labelColor

            case "album":
                textField?.stringValue = song.displayAlbum
                textField?.textColor = .labelColor

            case "favorite":
                textField?.stringValue = song.isFavorite ? "❤️" : ""
                textField?.alignment = .center

            case "download":
                if downloadManager.isDownloaded(songId: song.id) {
                    textField?.stringValue = "✓"
                    textField?.textColor = .secondaryLabelColor
                } else if let active = downloadManager.activeDownloads[song.id] {
                    switch active.state {
                    case .downloading:
                        textField?.stringValue = "↓"
                        textField?.textColor = .systemBlue
                    case .completed:
                        textField?.stringValue = "✓"
                        textField?.textColor = .systemGreen
                    case .failed:
                        textField?.stringValue = "!"
                        textField?.textColor = .systemRed
                    case .idle:
                        textField?.stringValue = ""
                    }
                } else {
                    textField?.stringValue = ""
                }
                textField?.alignment = .center

            case "duration":
                textField?.stringValue = song.formattedDuration
                textField?.alignment = .right
                textField?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
                textField?.textColor = .secondaryLabelColor

            case "plays":
                textField?.stringValue = "\(song.playCount)"
                textField?.alignment = .right
                textField?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
                textField?.textColor = .secondaryLabelColor

            default:
                textField?.stringValue = ""
            }

            return cellView
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard let tableView = notification.object as? NSTableView else { return }

            let selectedIndexes = tableView.selectedRowIndexes
            var newSelection = Set<Song.ID>()

            for index in selectedIndexes {
                if index < songs.count {
                    newSelection.insert(songs[index].id)
                }
            }

            currentSelection = newSelection
            selectionBinding.wrappedValue = newSelection
        }

        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard let sortDescriptor = tableView.sortDescriptors.first,
                  let key = sortDescriptor.key else { return }

            let column: SongSortColumn
            switch key {
            case "title": column = .title
            case "artist": column = .artist
            case "album": column = .album
            case "duration": column = .duration
            case "plays": column = .plays
            default: return
            }

            let newDescriptor = SongTableSortDescriptor(column: column, ascending: sortDescriptor.ascending)
            self.sortDescriptor = newDescriptor
            sortDescriptorBinding.wrappedValue = newDescriptor
        }

        @objc func doubleClickAction(_ sender: NSTableView) {
            let row = sender.clickedRow
            guard row >= 0, row < songs.count else { return }
            onDoubleClick?(songs[row])
        }

        // Context menu
        func tableView(_ tableView: NSTableView, menuFor event: NSEvent, row: Int) -> NSMenu? {
            // Ensure clicked row is selected
            if !tableView.selectedRowIndexes.contains(row) {
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }

            let selectedSongs = tableView.selectedRowIndexes.compactMap { index -> Song? in
                guard index < songs.count else { return nil }
                return songs[index]
            }

            return onContextMenu?(selectedSongs)
        }
    }
}

// MARK: - Custom NSTableView Subclass for Context Menu Support

class ContextMenuTableView: NSTableView {
    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)

        guard row >= 0 else {
            return super.menu(for: event)
        }

        if let coordinator = self.delegate as? SongTableView.Coordinator {
            return coordinator.tableView(self, menuFor: event, row: row)
        }

        return super.menu(for: event)
    }
}

// MARK: - Context Menu Handler

@MainActor
class ContextMenuHandler: NSObject {
    let songs: [Song]
    let playerVM: PlayerViewModel
    let libraryVM: LibraryViewModel
    let onEditMetadata: ([Song]) -> Void
    let onDeleteSongs: ([Song]) -> Void

    init(songs: [Song], playerVM: PlayerViewModel, libraryVM: LibraryViewModel, onEditMetadata: @escaping ([Song]) -> Void, onDeleteSongs: @escaping ([Song]) -> Void) {
        self.songs = songs
        self.playerVM = playerVM
        self.libraryVM = libraryVM
        self.onEditMetadata = onEditMetadata
        self.onDeleteSongs = onDeleteSongs
    }

    func createMenuItem(title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc func play() {
        guard let first = songs.first,
              let index = libraryVM.songs.firstIndex(where: { $0.id == first.id }) else { return }
        Task {
            await playerVM.play(songs: libraryVM.songs, startingAt: index)
        }
    }

    @objc func playNext() {
        for song in songs {
            playerVM.playNextInQueue(song)
        }
    }

    @objc func addToQueue() {
        for song in songs {
            playerVM.addToQueue(song)
        }
    }

    @objc func toggleFavorite() {
        guard let song = songs.first else { return }
        Task {
            await libraryVM.toggleFavorite(song)
        }
    }

    @objc func download() {
        guard let song = songs.first else { return }
        Task {
            await DownloadManager.shared.download(song: song)
        }
    }

    @objc func removeDownload() {
        guard let song = songs.first else { return }
        Task {
            await DownloadManager.shared.deleteDownload(songId: song.id)
        }
    }

    @objc func downloadAll() {
        let downloadManager = DownloadManager.shared
        let songsToDownload = songs.filter { !downloadManager.isDownloaded(songId: $0.id) }
        Task {
            for song in songsToDownload {
                await downloadManager.download(song: song)
            }
        }
    }

    @objc func addToPlaylist(_ sender: NSMenuItem) {
        guard let playlistId = sender.representedObject as? String else { return }
        Task {
            await libraryVM.addSongsToPlaylist(playlistId, songIds: songs.map { $0.id })
        }
    }

    @objc func editMetadata() {
        onEditMetadata(songs)
    }

    @objc func deleteSongs() {
        onDeleteSongs(songs)
    }
}
