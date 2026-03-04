import SwiftUI

/// Modal editor for song metadata
/// Supports both single song editing and bulk editing of multiple songs
struct SongMetadataEditor: View {
    let songs: [Song]
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel

    // Editing state
    @State private var title: String
    @State private var artistName: String
    @State private var albumName: String
    @State private var year: Int?
    @State private var genre: String
    @State private var track: Int?
    @State private var disc: Int?
    @State private var lyrics: String
    @State private var selectedTagIds: Set<Int>

    // Bulk edit enable flags (which fields to apply)
    @State private var applyTitle = false
    @State private var applyArtist = false
    @State private var applyAlbum = false
    @State private var applyYear = false
    @State private var applyGenre = false
    @State private var applyTrack = false
    @State private var applyDisc = false
    @State private var applyTags = false

    // Original tag IDs for calculating add/remove in bulk mode
    @State private var originalCommonTagIds: Set<Int>

    @State private var isSaving = false
    @State private var saveError: String?

    init(songs: [Song]) {
        self.songs = songs

        if songs.count == 1, let song = songs.first {
            // Single song edit - populate all fields
            _title = State(initialValue: song.title)
            _artistName = State(initialValue: song.artistName ?? "")
            _albumName = State(initialValue: song.albumName ?? "")
            _year = State(initialValue: song.year)
            _genre = State(initialValue: song.genre ?? "")
            _track = State(initialValue: song.track)
            _disc = State(initialValue: song.disc)
            _lyrics = State(initialValue: "")  // Lyrics fetched separately if needed

            let tagIds = Set((song.tags ?? []).map { $0.id })
            _selectedTagIds = State(initialValue: tagIds)
            _originalCommonTagIds = State(initialValue: tagIds)
        } else {
            // Bulk edit - populate with unanimous values only
            var title = ""
            var artistName = ""
            var albumName = ""
            var year: Int? = nil
            var genre = ""
            var track: Int? = nil
            var disc: Int? = nil

            let titles = Set(songs.map { $0.title })
            if titles.count == 1, let v = titles.first { title = v }

            let artists = Set(songs.compactMap { $0.artistName })
            if artists.count == 1, let v = artists.first { artistName = v }

            let albums = Set(songs.compactMap { $0.albumName })
            if albums.count == 1, let v = albums.first { albumName = v }

            let years = Set(songs.compactMap { $0.year })
            if years.count == 1, let v = years.first { year = v }

            let genres = Set(songs.compactMap { $0.genre })
            if genres.count == 1, let v = genres.first { genre = v }

            let tracks = Set(songs.compactMap { $0.track })
            if tracks.count == 1, let v = tracks.first { track = v }

            let discs = Set(songs.compactMap { $0.disc })
            if discs.count == 1, let v = discs.first { disc = v }

            // Common tags (intersection)
            let allTagSets = songs.map { Set(($0.tags ?? []).map { $0.id }) }
            let commonTags: Set<Int>
            if let first = allTagSets.first {
                commonTags = allTagSets.dropFirst().reduce(first) { $0.intersection($1) }
            } else {
                commonTags = []
            }

            _title = State(initialValue: title)
            _artistName = State(initialValue: artistName)
            _albumName = State(initialValue: albumName)
            _year = State(initialValue: year)
            _genre = State(initialValue: genre)
            _track = State(initialValue: track)
            _disc = State(initialValue: disc)
            _lyrics = State(initialValue: "")
            _selectedTagIds = State(initialValue: commonTags)
            _originalCommonTagIds = State(initialValue: commonTags)
        }
    }

    private var isBulkEdit: Bool { songs.count > 1 }

    private var editorTitle: String {
        if isBulkEdit {
            return "Edit \(songs.count) Songs"
        } else {
            return "Edit Metadata"
        }
    }

    private var canSave: Bool {
        if isBulkEdit {
            // At least one field must be enabled
            return applyTitle || applyArtist || applyAlbum || applyYear ||
                   applyGenre || applyTrack || applyDisc || applyTags
        } else {
            // Single edit - just need non-empty title
            return !title.isEmpty
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(isSaving)

                Spacer()

                Text(editorTitle)
                    .font(.headline)

                Spacer()

                Button("Save") {
                    saveChanges()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave || isSaving)
            }
            .padding()

            Divider()

            // Form
            Form {
                basicInfoSection
                detailsSection
                tagsSection

                if !isBulkEdit {
                    lyricsSection
                }
            }
            .formStyle(.grouped)

            if isSaving {
                ProgressView("Saving...")
                    .padding()
            }
        }
        .frame(width: 500, height: isBulkEdit ? 500 : 600)
        .alert("Save Failed", isPresented: .init(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "Unknown error")
        }
    }

    // MARK: - Form Sections

    private var basicInfoSection: some View {
        Section("Basic Info") {
            MetadataFieldRow(
                label: "Title",
                value: $title,
                placeholder: isBulkEdit ? placeholderForField(\.title) : "",
                enabled: isBulkEdit ? $applyTitle : nil
            )

            MetadataFieldRow(
                label: "Artist",
                value: $artistName,
                placeholder: isBulkEdit ? placeholderForField(\.artistName) : "",
                enabled: isBulkEdit ? $applyArtist : nil
            )

            MetadataFieldRow(
                label: "Album",
                value: $albumName,
                placeholder: isBulkEdit ? placeholderForField(\.albumName) : "",
                enabled: isBulkEdit ? $applyAlbum : nil
            )
        }
    }

    private var detailsSection: some View {
        Section("Details") {
            MetadataNumberFieldRow(
                label: "Year",
                value: $year,
                placeholder: isBulkEdit ? placeholderForNumberField(\.year) : "",
                enabled: isBulkEdit ? $applyYear : nil
            )

            MetadataFieldRow(
                label: "Genre",
                value: $genre,
                placeholder: isBulkEdit ? placeholderForField(\.genre) : "",
                enabled: isBulkEdit ? $applyGenre : nil
            )

            MetadataNumberFieldRow(
                label: "Track #",
                value: $track,
                placeholder: isBulkEdit ? placeholderForNumberField(\.track) : "",
                enabled: isBulkEdit ? $applyTrack : nil
            )

            MetadataNumberFieldRow(
                label: "Disc #",
                value: $disc,
                placeholder: isBulkEdit ? placeholderForNumberField(\.disc) : "",
                enabled: isBulkEdit ? $applyDisc : nil
            )
        }
    }

    private var tagsSection: some View {
        Section("Tags") {
            TagSelector(
                availableTags: libraryVM.tags,
                selectedTagIds: $selectedTagIds,
                enabled: isBulkEdit ? $applyTags : nil,
                showMultipleValuesIndicator: isBulkEdit && !applyTags && hasMultipleTagValues()
            )
        }
    }

    private var lyricsSection: some View {
        Section("Lyrics") {
            TextEditor(text: $lyrics)
                .font(.body)
                .frame(minHeight: 100)
        }
    }

    // MARK: - Helpers

    private func placeholderForField(_ keyPath: KeyPath<Song, String?>) -> String {
        let values = Set(songs.compactMap { $0[keyPath: keyPath] })
        if values.count == 1, let value = values.first {
            return value
        }
        return "Multiple Values"
    }

    private func placeholderForField(_ keyPath: KeyPath<Song, String>) -> String {
        let values = Set(songs.map { $0[keyPath: keyPath] })
        if values.count == 1, let value = values.first {
            return value
        }
        return "Multiple Values"
    }

    private func placeholderForNumberField(_ keyPath: KeyPath<Song, Int?>) -> String {
        let values = Set(songs.compactMap { $0[keyPath: keyPath] })
        if values.count == 1, let value = values.first {
            return String(value)
        }
        return "Multiple Values"
    }

    private func hasMultipleTagValues() -> Bool {
        // Treat nil tags as empty array
        let allTagSets = songs.map { Set(($0.tags ?? []).map { $0.id }) }
        guard let first = allTagSets.first else { return false }
        return !allTagSets.allSatisfy { $0 == first }
    }

    // MARK: - Save

    private func saveChanges() {
        isSaving = true
        saveError = nil

        Task {
            let success: Bool
            if isBulkEdit {
                success = await saveBulkChanges()
            } else {
                success = await saveSingleSongChanges()
            }

            await MainActor.run {
                isSaving = false
                if success {
                    dismiss()
                } else {
                    saveError = libraryVM.error ?? "Failed to save changes"
                }
            }
        }
    }

    private func saveSingleSongChanges() async -> Bool {
        guard let song = songs.first else { return false }

        // Build update request with only changed fields
        let request = UpdateSongRequest(
            title: title != song.title ? title : nil,
            artistName: artistName != (song.artistName ?? "") ? artistName : nil,
            albumName: albumName != (song.albumName ?? "") ? albumName : nil,
            year: year != song.year ? year : nil,
            track: track != song.track ? track : nil,
            disc: disc != song.disc ? disc : nil,
            genre: genre != (song.genre ?? "") ? genre : nil,
            lyrics: lyrics.isEmpty ? nil : lyrics
        )

        // Update song metadata
        let updatedSong = await libraryVM.updateSong(song.id, updates: request)
        guard updatedSong != nil else { return false }

        // Update tags if changed
        let currentTagIds = Set((song.tags ?? []).map { $0.id })
        if selectedTagIds != currentTagIds {
            let addTagIds = Array(selectedTagIds.subtracting(currentTagIds))
            let removeTagIds = Array(currentTagIds.subtracting(selectedTagIds))
            let tagsUpdated = await libraryVM.updateSongTags(song.id, addTagIds: addTagIds, removeTagIds: removeTagIds)
            if !tagsUpdated { return false }
        }

        return true
    }

    private func saveBulkChanges() async -> Bool {
        let songIds = songs.map { $0.id }

        // Calculate tag changes
        let addTagIds = applyTags ? Array(selectedTagIds.subtracting(originalCommonTagIds)) : nil
        let removeTagIds = applyTags ? Array(originalCommonTagIds.subtracting(selectedTagIds)) : nil

        let request = BulkUpdateSongsRequest(
            songIds: songIds,
            title: applyTitle ? title : nil,
            artistName: applyArtist ? artistName : nil,
            albumName: applyAlbum ? albumName : nil,
            year: applyYear ? year : nil,
            track: applyTrack ? track : nil,
            disc: applyDisc ? disc : nil,
            genre: applyGenre ? genre : nil,
            addTagIds: addTagIds,
            removeTagIds: removeTagIds
        )

        let updatedSongs = await libraryVM.bulkUpdateSongs(songIds, updates: request)
        return !updatedSongs.isEmpty
    }
}

#Preview {
    let song = Song(
        id: "1",
        title: "Test Song",
        length: 180,
        artistName: "Test Artist",
        albumName: "Test Album"
    )

    return SongMetadataEditor(songs: [song])
        .environmentObject(LibraryViewModel())
}
