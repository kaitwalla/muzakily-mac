# MuzakilyMac - Claude Development Guide

This document provides context for Claude when working on this project.

## Project Overview

MuzakilyMac is a native macOS music streaming app built with SwiftUI. It connects to a Muzakily backend server via REST API to stream music, manage playlists, and organize a music library.

**Target:** macOS 14.0+ (Sonoma)
**Language:** Swift
**UI Framework:** SwiftUI
**Architecture:** MVVM with shared singleton managers

## Project Structure

```
Muzakily/
├── App/
│   ├── MuzakilyApp.swift          # App entry point with WindowGroup, MenuBarExtra, SwiftData
│   └── Commands.swift             # Menu bar commands and keyboard shortcuts
├── Models/
│   ├── Song.swift                 # Song model with album/artist relationships
│   ├── Album.swift                # Album model
│   ├── Artist.swift               # Artist model
│   ├── Playlist.swift             # Playlist model (supports smart playlists)
│   ├── Tag.swift                  # Tag model for song organization
│   ├── SmartFolder.swift          # Hierarchical smart folder model
│   ├── DownloadedSong.swift       # SwiftData model for offline downloads
│   ├── LocalSong.swift            # SwiftData model for local library files
│   ├── SyncProfile.swift          # SwiftData model for device sync profiles
│   ├── Device.swift               # Multi-device remote control model
│   ├── AdminModels.swift          # Library scan status models
│   └── APIResponses.swift         # API response wrappers, pagination, errors
├── Views/
│   ├── ContentView.swift          # Main navigation container
│   ├── Auth/
│   │   └── LoginView.swift        # Login screen with server URL input
│   ├── Library/
│   │   ├── SongsView.swift        # Song list with sorting/filtering
│   │   ├── AlbumsView.swift       # Album grid view
│   │   ├── ArtistsView.swift      # Artist list/grid
│   │   ├── FavoritesView.swift    # Favorited songs
│   │   └── TagDetailView.swift    # Songs filtered by tag
│   ├── SmartFolders/
│   │   └── SmartFolderSongsView.swift  # Songs in smart folder
│   ├── Downloads/
│   │   ├── DownloadsView.swift    # Downloaded songs list
│   │   └── DownloadButton.swift   # Reusable download component
│   ├── Player/
│   │   ├── NowPlayingView.swift   # Full-screen player modal
│   │   ├── MiniPlayerView.swift   # Bottom bar mini player
│   │   └── DevicePickerView.swift # Multi-device selection
│   ├── Playlists/
│   │   ├── PlaylistDetailView.swift
│   │   └── SmartPlaylistEditor.swift
│   ├── Search/
│   │   └── SearchView.swift       # Global search results
│   ├── Settings/
│   │   ├── SettingsView.swift
│   │   ├── AudioQualitySettingsView.swift  # Streaming/download quality
│   │   ├── LocalLibrarySettingsView.swift  # Local folder picker
│   │   ├── DeviceSyncSettingsView.swift    # Sync profile config
│   │   └── AdminSettingsView.swift         # Library scan controls
│   ├── Sync/
│   │   └── SyncProgressView.swift # Device sync progress
│   ├── Upload/
│   │   └── UploadView.swift       # Admin file upload
│   └── Sidebar/
│       └── SidebarView.swift      # Navigation sidebar
├── ViewModels/
│   ├── AuthViewModel.swift
│   ├── LibraryViewModel.swift     # Manages songs, albums, artists, playlists, tags
│   ├── PlayerViewModel.swift      # UI state for player views
│   ├── SearchViewModel.swift      # Search state and debouncing
│   └── AdminViewModel.swift       # Library scan operations
├── Services/
│   ├── APIConfig.swift            # API endpoints and configuration
│   ├── APIClient.swift            # Network layer (actor-based)
│   ├── AuthManager.swift          # Authentication state (singleton)
│   ├── PlayerManager.swift        # Audio playback with local file priority
│   ├── KeychainHelper.swift       # Secure token/credentials storage
│   ├── DownloadManager.swift      # Background download handling
│   ├── LocalLibraryManager.swift  # Local folder scanning
│   ├── DeviceSyncManager.swift    # Portable player sync
│   ├── AudioTranscoder.swift      # MP3 transcoding
│   ├── RemoteControlManager.swift # WebSocket device control
│   ├── HandoffManager.swift       # iOS Handoff via NSUserActivity
│   ├── UploadManager.swift        # Multipart file upload
│   └── AudioQualitySettings.swift # Streaming/download quality preferences
└── Resources/
    ├── Info.plist                 # Includes NSUserActivityTypes
    ├── Muzakily.entitlements      # File access, bookmarks, USB
    └── Assets.xcassets/
```

## Key Architecture Patterns

### Singletons (Shared Managers)
- `AuthManager.shared` - Authentication state, login/logout
- `PlayerManager.shared` - Audio playback, queue management
- `APIClient.shared` - Network requests (actor for thread safety)
- `DownloadManager.shared` - Offline downloads with SwiftData
- `LocalLibraryManager.shared` - Local folder scanning
- `DeviceSyncManager.shared` - Portable player sync
- `RemoteControlManager.shared` - Multi-device control
- `HandoffManager.shared` - iOS Handoff
- `UploadManager.shared` - Admin file uploads
- `AudioTranscoder.shared` - MP3 transcoding

### ViewModels
- Created as `@StateObject` in views
- `LibraryViewModel` - Primary data source for library content
- `PlayerViewModel` - UI state wrapper around PlayerManager
- `SearchViewModel` - Search text with debouncing

### Environment Objects
Views receive managers via `.environmentObject()`:
```swift
ContentView()
    .environmentObject(authManager)
    .environmentObject(playerManager)
```

## API Integration

**Important:** The API documentation in `api-documentation/api/` is the source of truth for all endpoint details, request/response formats, and behavior. Always consult it before implementing or modifying API calls.

### Base URL Configuration
- Stored in Keychain, user-configurable at login
- Default: `https://your-server.com/api/v1`
- All endpoints defined in `APIConfig.Endpoints`

### Authentication
- Bearer token stored in Keychain
- 401 responses trigger automatic logout via `AuthManager.handleUnauthorized()`
- Login requires: email, password, server URL

### Key Endpoints
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/login` | POST | Authenticate, returns token |
| `/logout` | POST | Invalidate token |
| `/songs` | GET | Paginated song list |
| `/songs/{id}` | GET | Single song details |
| `/songs/{id}` | PATCH | Update song metadata (admin) |
| `/songs/bulk` | PUT | Bulk update songs (admin) |
| `/songs/{id}/stream` | GET | Get streaming URL |
| `/songs/{id}/download` | GET | Download song file |
| `/songs/{id}/tags` | POST/DELETE | Add/remove tags from song |
| `/songs/upload` | POST | Upload audio file (admin) |
| `/albums` | GET | Paginated album list |
| `/albums/{id}/cover` | POST | Upload album cover (admin) |
| `/albums/{id}/refresh-cover` | POST | Fetch cover from external sources (admin) |
| `/artists` | GET | Paginated artist list |
| `/playlists` | GET/POST | List/create playlists |
| `/playlists/{id}/songs` | GET/POST/DELETE | Manage playlist songs (paginated) |
| `/tags` | GET | List all tags |
| `/favorites` | GET/POST/DELETE | Manage favorites |
| `/search` | GET | Full-text search |
| `/smart-folders` | GET | Hierarchical smart folders |
| `/smart-folders/{id}/songs` | GET | Songs in smart folder |
| `/devices` | GET/POST/DELETE | Device registration |
| `/devices/commands` | POST | Send remote commands |
| `/admin/library/scan` | POST | Trigger library scan |
| `/admin/library/scan/status` | GET | Scan progress |
| `/interactions/play` | POST | Record play for analytics |

### Song Metadata Update (Admin)
**Single song:** `PATCH /songs/{id}`
- Fields: title, artist_name, album_name, year, track, disc, genre, lyrics
- May create new artist/album if names don't match existing

**Bulk update:** `PUT /songs/bulk`
- Fields: song_ids (required), title, artist_name, album_name, year, track, disc, genre, add_tag_ids, remove_tag_ids
- No lyrics support in bulk mode

**Tag management:** Separate endpoints
- `POST /songs/{id}/tags` with `{"tag_ids": [1, 2]}`
- `DELETE /songs/{id}/tags` with `{"tag_ids": [1, 2]}`

**Album covers:** Managed at album level
- `POST /albums/{id}/cover` - Upload custom cover (multipart)
- `POST /albums/{id}/refresh-cover` - Fetch from MusicBrainz/Discogs

### Request Pattern
```swift
let response: SongResponse = try await APIClient.shared.request(
    endpoint: APIConfig.Endpoints.songs,
    method: .get,
    queryItems: [URLQueryItem(name: "page", value: "1")]
)
```

## Audio Playback

### PlayerManager
- Uses `AVPlayer` for streaming
- Streams via presigned URLs from `/songs/{id}/stream`
- Supports queue, shuffle, repeat modes
- Media key support via `MPRemoteCommandCenter`
- Now Playing info via `MPNowPlayingInfoCenter`

### Playback Flow
1. Call `PlayerManager.shared.play(song:)` or `play(songs:startingAt:)`
2. Fetches stream URL from API
3. Creates `AVPlayerItem` and plays
4. Updates Now Playing info for Control Center/media keys
5. Records play after 30s or 50% played (whichever is first)

## Data Models

### Song
```swift
struct Song: Identifiable, Codable, Hashable {
    let id: Int
    let title: String
    let duration: Int          // Seconds
    let album: Album?
    let artist: Artist?
    let tags: [Tag]?
    let isFavorite: Bool
    let playCount: Int
    // ... more fields
}
```

### Key Relationships
- Song has optional Album and Artist
- Song has optional array of Tags
- Playlist contains Songs (via playlist_songs pivot)
- Playlist can be "smart" with rules for dynamic content

### Playlist
```swift
struct Playlist: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let slug: String?
    let description: String?
    let cover: String?              // URL string
    let isSmart: Bool               // is_smart in JSON
    let rules: [SmartPlaylistRuleGroup]?
    let songCount: Int?             // song_count in JSON
    let totalLength: Double?        // total_length in JSON (seconds)
    let createdAt: String?          // created_at in JSON
    let updatedAt: String?          // updated_at in JSON
}
```

### Playlist Songs Pagination
All paginated endpoints use Laravel's standard pagination format:

**Request:** `GET /playlists/{id}/songs?page=1&per_page=100`

**Response meta:**
```json
{
  "meta": {
    "current_page": 1,
    "from": 1,
    "last_page": 3,
    "per_page": 100,
    "to": 100,
    "total": 250
  }
}
```

Use `PaginationMeta` from `APIResponses.swift` to decode. Max `per_page` is 500.

## UI Components

### Navigation
- `NavigationSplitView` with sidebar and detail
- Sidebar sections: Songs, Albums, Artists, Favorites, Downloads, Upload (admin), Playlists, Smart Folders, Tags

### Mini Player
- Fixed at bottom when song is playing
- Shows current song, progress, play/pause

### Search
- Global search field in toolbar
- Debounced (300ms) before API call
- Shows results in SearchView

## Notifications

Custom notifications for cross-view communication:
- `.refreshLibrary` - Trigger library reload
- `.focusSearch` - Focus search field (via Cmd+F)

## Keyboard Shortcuts

Defined in `Commands.swift`:
- Space: Play/Pause
- Cmd+Left/Right: Previous/Next track
- Cmd+Up/Down: Volume
- Cmd+F: Focus search
- Cmd+L: Toggle favorite
- Cmd+N: New playlist

## Menu Bar Extra

A mini player accessible from the menu bar:
```swift
MenuBarExtra("Muzakily", systemImage: "music.note") {
    MenuBarPlayerView()
}
.menuBarExtraStyle(.window)
```

## Common Development Tasks

### Adding a New API Endpoint
1. Add endpoint to `APIConfig.Endpoints`
2. Create request/response models if needed
3. Add method to relevant ViewModel or Manager
4. Use `APIClient.shared.request()` with proper generics

### Adding a New View
1. Create SwiftUI view in appropriate `Views/` subfolder
2. Inject needed ViewModels as `@StateObject` or `@EnvironmentObject`
3. Add navigation from `ContentView` or `SidebarView`

### Adding a New Model
1. Create `Codable` struct in `Models/`
2. Use `CodingKeys` for snake_case -> camelCase mapping
3. Add response wrapper struct if paginated

## Testing Considerations

- API requires valid backend server
- Test with mock data by creating test API responses
- PlayerManager requires audio output device

## Design Document Reference

Full implementation plan with API details, Swift code examples, and macOS-specific features:
`docs/developer/mac-app.md` (in the main Muzakily repository)

## Current Implementation Status

**Implemented:**
- Authentication (login/logout) with `isAdmin` user property
- Song/Album/Artist browsing with pagination
- Playlist management (create, delete, add/remove songs)
- Tag browsing
- Favorites
- Audio playback with queue
- Shuffle and repeat modes
- Media key support
- Menu bar mini player
- Search with debouncing
- Keyboard shortcuts
- **Smart Folders** - Hierarchical browsing with OutlineGroup
- **Offline Downloads** - SwiftData persistence, background downloads, download context menu
- **Local Library Cache** - Folder scanning, metadata extraction, song matching
- **Portable Audio Player Sync** - Volume detection, file copying, M3U generation, MP3 transcoding
- **Multi-Device Remote Control** - WebSocket-based device registration and command handling
- **Handoff with iOS** - NSUserActivity for now playing state
- **File Upload** - Admin-only multipart upload with drag-drop
- **Admin Features** - Library scan trigger and status monitoring
- **Play Count Tracking** - Records plays after 30s or 50% threshold
- **Audio Quality Settings** - Streaming/download format and bitrate selection (cache-aware)

**Not Yet Implemented:**
- Recently Played view (`/songs/recently-played` endpoint)
- Lyrics display (data exists on Song model)
- Player state sync (`/player/state`, `/player/sync` - for "continue on another device" feature)

## Code Style Notes

- Use `@MainActor` for ViewModels and Managers
- Prefer `async/await` over callbacks
- Use `actor` for thread-safe singletons (APIClient)
- Models are `Codable` + `Identifiable` + `Hashable`
- Use `@Published` for observable state
- Combine only used for specific patterns (debouncing, KVO)
