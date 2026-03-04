import Foundation

// MARK: - Single Song Update

/// Request body for PATCH /songs/{id}
struct UpdateSongRequest: Codable {
    let title: String?
    let artistName: String?
    let albumName: String?
    let year: Int?
    let track: Int?
    let disc: Int?
    let genre: String?
    let lyrics: String?

    enum CodingKeys: String, CodingKey {
        case title
        case artistName = "artist_name"
        case albumName = "album_name"
        case year, track, disc, genre, lyrics
    }

    init(
        title: String? = nil,
        artistName: String? = nil,
        albumName: String? = nil,
        year: Int? = nil,
        track: Int? = nil,
        disc: Int? = nil,
        genre: String? = nil,
        lyrics: String? = nil
    ) {
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.year = year
        self.track = track
        self.disc = disc
        self.genre = genre
        self.lyrics = lyrics
    }
}

// MARK: - Bulk Update Songs

/// Request body for PUT /songs/bulk
struct BulkUpdateSongsRequest: Codable {
    let songIds: [String]
    let title: String?
    let artistName: String?
    let albumName: String?
    let year: Int?
    let track: Int?
    let disc: Int?
    let genre: String?
    let addTagIds: [Int]?
    let removeTagIds: [Int]?

    enum CodingKeys: String, CodingKey {
        case songIds = "song_ids"
        case title
        case artistName = "artist_name"
        case albumName = "album_name"
        case year, track, disc, genre
        case addTagIds = "add_tag_ids"
        case removeTagIds = "remove_tag_ids"
    }

    init(
        songIds: [String],
        title: String? = nil,
        artistName: String? = nil,
        albumName: String? = nil,
        year: Int? = nil,
        track: Int? = nil,
        disc: Int? = nil,
        genre: String? = nil,
        addTagIds: [Int]? = nil,
        removeTagIds: [Int]? = nil
    ) {
        self.songIds = songIds
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.year = year
        self.track = track
        self.disc = disc
        self.genre = genre
        self.addTagIds = addTagIds
        self.removeTagIds = removeTagIds
    }
}

/// Response for bulk update (array of updated songs)
struct BulkUpdateSongsResponse: Codable {
    let data: [Song]
}

// MARK: - Tag Management

/// Request body for POST/DELETE /songs/{id}/tags
struct SongTagsRequest: Codable {
    let tagIds: [Int]

    enum CodingKeys: String, CodingKey {
        case tagIds = "tag_ids"
    }
}

/// Response for song tags operations
struct SongTagsResponse: Codable {
    let data: SongTagsData

    struct SongTagsData: Codable {
        let songId: String
        let tags: [Tag]

        enum CodingKeys: String, CodingKey {
            case songId = "song_id"
            case tags
        }
    }
}
