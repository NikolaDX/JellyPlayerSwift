//
//  SearchView-ViewModel.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 11. 8. 2026..
//

import Foundation

extension SearchView {
    @Observable
    class ViewModel {
        let libraryService = LibraryService.shared
        let downloadService = DownloadService.shared
        
        var searchQuery: String = "" {
            didSet {
               scheduleSearch()
            }
        }
        
        var includesLibrary: Bool = true {
            didSet {
                guard includesLibrary != oldValue else { return }
                updateResults()
            }
        }
        
        private(set) var playlists: [Playlist] = []
        private(set) var artists: [Artist] = []
        private(set) var albums: [Album] = []
        private(set) var songs: [Song] = []
        private(set) var genres: [Genre] = []
        private(set) var downloads: [Song] = []
        
        private var debouncedQuery: String = "" {
            didSet {
                guard debouncedQuery != oldValue else { return }
                updateResults()
            }
        }
        private var searchTask: Task<Void, Never>?
        
        private func scheduleSearch() {
            searchTask?.cancel()
            let query = searchQuery
            
            guard !query.isEmpty else {
                debouncedQuery = ""
                return
            }
            
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
                debouncedQuery = query
            }
        }
        
        var hasQuery: Bool {
            !debouncedQuery.isEmpty
        }

        var hasResults: Bool {
            !(playlists.isEmpty && artists.isEmpty && albums.isEmpty && songs.isEmpty && genres.isEmpty && downloads.isEmpty)
        }
        
        private func updateResults() {
            let query = debouncedQuery
            guard !query.isEmpty else {
                playlists = []
                artists = []
                albums = []
                songs = []
                genres = []
                downloads = []
                return
            }
            
            let matches = { (name: String) in name.localizedCaseInsensitiveContains(query) }
            
            if includesLibrary {
                playlists = libraryService.playlists.filter { matches($0.Name) }
                artists = libraryService.artists.filter { matches($0.Name) }
                albums = libraryService.albums.filter { matches($0.Name) }
                songs = libraryService.songs.filter { matches($0.Name) }
                genres = libraryService.genres.filter { matches($0.Name) }
            } else {
                playlists = []
                artists = []
                albums = []
                songs = []
                genres = []
            }
            downloads = downloadService.downloads.filter { matches($0.Name) }
        }
    }
}
