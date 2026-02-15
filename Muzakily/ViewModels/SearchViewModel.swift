import Foundation
import SwiftUI
import Combine

@MainActor
class SearchViewModel: ObservableObject {
    @Published var searchText = ""
    @Published var selectedTab: SearchTab = .all
    @Published var isSearching = false

    @Published var songs: [Song] = []
    @Published var albums: [Album] = []
    @Published var artists: [Artist] = []
    @Published var playlists: [Playlist] = []

    @Published var error: String?

    private var searchCancellable: AnyCancellable?
    private var searchTask: Task<Void, Never>?

    init() {
        setupSearch()
    }

    private func setupSearch() {
        searchCancellable = $searchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.searchTask?.cancel()
                self?.searchTask = Task {
                    await self?.search(query: text)
                }
            }
    }

    func search(query: String) async {
        guard !query.isEmpty else {
            clearResults()
            return
        }

        isSearching = true
        error = nil

        do {
            let queryItems = [URLQueryItem(name: "q", value: query)]

            let response: SearchResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.search,
                queryItems: queryItems
            )

            songs = response.songs ?? []
            albums = response.albums ?? []
            artists = response.artists ?? []
            playlists = response.playlists ?? []

        } catch {
            self.error = "Search failed: \(error.localizedDescription)"
        }

        isSearching = false
    }

    func clearResults() {
        songs = []
        albums = []
        artists = []
        playlists = []
    }

    func clear() {
        searchText = ""
        clearResults()
    }

    var hasResults: Bool {
        !songs.isEmpty || !albums.isEmpty || !artists.isEmpty || !playlists.isEmpty
    }

    var totalCount: Int {
        songs.count + albums.count + artists.count + playlists.count
    }
}

enum SearchTab: String, CaseIterable {
    case all = "All"
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"

    var icon: String {
        switch self {
        case .all: return "magnifyingglass"
        case .songs: return "music.note"
        case .albums: return "square.stack"
        case .artists: return "person.2"
        case .playlists: return "music.note.list"
        }
    }
}
