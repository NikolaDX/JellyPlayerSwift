//
//  LibraryService.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 5. 8. 2026..
//

import Foundation

struct LibraryRefreshOptions: OptionSet {
    let rawValue: Int
    
    static let songs = Self(rawValue: 1 << 0)
    static let albums = Self(rawValue: 1 << 1)
    static let playlists = Self(rawValue: 1 << 2)
    static let artists = Self(rawValue: 1 << 3)
    static let genres = Self(rawValue: 1 << 4)
    
    static let all: Self = [
        .songs,
        .albums,
        .playlists,
        .artists,
        .genres
    ]
}

@Observable
final class LibraryService {
    static let shared = LibraryService()
    
    private init() {}
    
    private(set) var songs: [Song] = []
    private(set) var albums: [Album] = []
    private(set) var playlists: [Playlist] = []
    private(set) var artists: [Artist] = []
    private(set) var genres: [Genre] = []
    
    private(set) var isLoading: Bool = false
    private(set) var hasLoadedOnce: Bool = false
    private(set) var lastError: Error?
    
    private var lastFetched: Date?
    private let cacheLifetime: TimeInterval = 300
    
    private let songsService = SongsService()
    private let albumService = AlbumService()
    private let playlistsService = PlaylistsService()
    private let artistsService = ArtistsService()
    private let genresService = GenresService()
    
    private func cacheUrl(for name: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("\(name).json")
    }
    
    private func saveCache<T: Encodable>(_ value: T, name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: cacheUrl(for: name), options: .atomic)
    }
    
    private func loadCache<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: cacheUrl(for: name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    
    func loadAll(options: LibraryRefreshOptions = .all, forceRefresh: Bool = false) async {
        if !hasLoadedOnce {
            songs = loadCache([Song].self, name: "songs") ?? songs
            albums = loadCache([Album].self, name: "albums") ?? albums
            playlists = loadCache([Playlist].self, name: "playlists") ?? playlists
            artists = loadCache([Artist].self, name: "artists") ?? artists
            genres = loadCache([Genre].self, name: "genres") ?? genres
        }
        
        if !forceRefresh,
           hasLoadedOnce,
           let lastFetched,
           Date().timeIntervalSince(lastFetched) < cacheLifetime {
            return
        }
        
        isLoading = true
        lastError = nil
        
        async let songsResult = fetch(.songs, in: options, using: songsService.fetchAllSongs)
        async let albumsResult = fetch(.albums, in: options, using: albumService.fetchAlbums)
        async let playlistsResult = fetch(.playlists, in: options, using: playlistsService.fetchPlaylists)
        async let artistsResult = fetch(.artists, in: options, using: artistsService.fetchArtists)
        async let genresResult = fetch(.genres, in: options, using: genresService.fetchGenres)
        
        store(await songsResult, in: \.songs, cacheName: "songs")
        store(await albumsResult, in: \.albums, cacheName: "albums")
        store(await playlistsResult, in: \.playlists, cacheName: "playlists")
        store(await artistsResult, in: \.artists, cacheName: "artists")
        store(await genresResult, in: \.genres, cacheName: "genres")
        
        lastFetched = lastError == nil ? Date() : nil
        hasLoadedOnce = true
        isLoading = false
    }
    
    private func fetch<T>(
        _ part: LibraryRefreshOptions,
        in options: LibraryRefreshOptions,
        using load: () async throws -> [T]
    ) async -> Result<[T], Error>? {
        guard options.contains(part) else { return nil }
        do {
            return .success(try await load())
        } catch {
            return .failure(error)
        }
    }
    
    private func store<T: Encodable>(
        _ result: Result<[T], Error>?,
        in keyPath: ReferenceWritableKeyPath<LibraryService, [T]>,
        cacheName: String
    ) {
        switch result {
        case .success(let fetched):
            self[keyPath: keyPath] = fetched
            saveCache(fetched, name: cacheName)
        case .failure(let error):
            lastError = error
        case nil:
            break
        }
    }
    
    // MARK: - ALBUM
    
    func album(id: String) -> Album? {
        albums.first { $0.Id == id }
    }
    
    func fetchAlbumTracks(for albumId: String) -> [Song] {
        songs.filter {
            if let songAlbumId = $0.AlbumId {
                return songAlbumId == albumId
            } else {
                return false
            }
        }
    }
    
    // MARK: - ARTISTS
    
    func fetchArtistAlbums(for artistId: String) -> [Album] {
        albums.filter { album in
            album.AlbumArtists.contains { $0.Id == artistId }
        }
    }
    
    // MARK: - GENRES
   
    func fetchGenreAlbums(genre: String) -> [Album] {
        albums.filter { album in
            if let albumGenres = album.Genres {
                return albumGenres.contains(genre)
            } else {
                return false
            }
        }
    }
    
    // MARK: - PLAYLISTS

    func refreshPlaylists() async {
        store(await fetch(.playlists, in: .playlists, using: playlistsService.fetchPlaylists), in: \.playlists, cacheName: "playlists")
    }

    func renamePlaylist(id: String, newName: String) {
        guard let index = playlists.firstIndex(where: { $0.Id == id }) else { return }
        playlists[index].Name = newName
    }
    
    func removePlaylist(playlistId: String) {
        playlists.removeAll(where: { $0.Id == playlistId })
    }
    
    func playlistSongs(for playlistId: String) -> [Song]? {
        guard let songIds = playlists.first(where: { $0.Id == playlistId })?.songIds,
              !songIds.isEmpty else { return nil }
        let songsById = Dictionary(songs.map { ($0.Id, $0) }, uniquingKeysWith: { first, _ in first })
        let resolved = songIds.compactMap { songsById[$0] }
        return resolved.count == songIds.count ? resolved : nil
    }

    func setPlaylistSongIds(_ songIds: [String], for playlistId: String) {
        updatePlaylist(playlistId) { $0.songIds = songIds }
    }

    func addSongIds(_ songIds: [String], toPlaylist playlistId: String) {
        updatePlaylist(playlistId) { playlist in
            if let existing = playlist.songIds {
                playlist.songIds = existing + songIds
            } else {
                playlist.NumberOfSongs = (playlist.NumberOfSongs ?? 0) + songIds.count
            }
        }
    }

    func removeSongIds(_ songIds: [String], fromPlaylist playlistId: String) {
        let removed = Set(songIds)
        updatePlaylist(playlistId) { playlist in
            if let existing = playlist.songIds {
                playlist.songIds = existing.filter { !removed.contains($0) }
            } else {
                playlist.NumberOfSongs = max((playlist.NumberOfSongs ?? 0) - songIds.count, 0)
            }
        }
    }

    private func updatePlaylist(_ playlistId: String, _ change: (inout Playlist) -> Void) {
        guard let index = playlists.firstIndex(where: { $0.Id == playlistId }) else { return }
        change(&playlists[index])
        if let songIds = playlists[index].songIds {
            playlists[index].NumberOfSongs = songIds.count
        }
        saveCache(playlists, name: "playlists")
    }
    
    // MARK: - SONGS

    func album(for song: Song) -> Album? {
        guard let albumId = song.AlbumId else { return nil }
        return album(id: albumId)
    }

    func artists(for song: Song) -> [Artist] {
        let knownArtists = artists + (album(for: song)?.AlbumArtists ?? [])
        return song.Artists.compactMap { name in
            knownArtists.first { $0.Name == name }
        }
    }
    
    func isFavorite(songId: String) -> Bool {
        songs.first(where: { $0.Id == songId })?.UserData.IsFavorite ?? false
    }
    
    func fetchFavorites() -> [Song] {
        songs.filter { $0.UserData.IsFavorite }
    }
    
    func setFavorite(for songId: String, isFavorite: Bool) {
        guard let index = songs.firstIndex(where: { $0.Id == songId }) else { return }
        songs[index].UserData.IsFavorite = isFavorite
    }
    
}
