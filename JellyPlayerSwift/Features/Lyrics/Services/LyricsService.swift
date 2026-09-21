//
//  LyricsService.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 21. 9. 2026..
//

import Foundation

class LyricsService {
    static let shared = LyricsService()
    private init() { }

    private struct CacheEntry: Codable {
        var synced: String?
        var plain: String?
        var fetchedAt: Date
    }

    private let negativeTTL: TimeInterval = 60 * 60 * 24

    private var cacheDirectory: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func lyrics(for song: Song, duration: TimeInterval) async -> LyricsResult? {
        if let entry = readCache(id: song.Id) {
            if entry.synced != nil || entry.plain != nil {
                return makeResult(synced: entry.synced, plain: entry.plain)
            }
            if Date().timeIntervalSince(entry.fetchedAt) < negativeTTL { return nil }
        }

        let fetched = try? await fetchLRCLib(
            title: song.Name,
            artist: song.Artists.first ?? "",
            album: song.Album,
            duration: duration
        )

        guard let fetched else { return nil }

        writeCache(id: song.Id, CacheEntry(
            synced: fetched.syncedLyrics,
            plain: fetched.plainLyrics,
            fetchedAt: Date()
        ))
        return makeResult(synced: fetched.syncedLyrics, plain: fetched.plainLyrics)
    }


    private struct FetchOutcome { let syncedLyrics: String?; let plainLyrics: String? }

    private func fetchLRCLib(title: String, artist: String, album: String?, duration: TimeInterval) async throws -> FetchOutcome {
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            .init(name: "track_name", value: title),
            .init(name: "artist_name", value: artist)
        ]
        if let album, !album.isEmpty { comps.queryItems?.append(.init(name: "album_name", value: album)) }
        if duration > 0 { comps.queryItems?.append(.init(name: "duration", value: String(Int(duration.rounded())))) }

        var request = URLRequest(url: comps.url!)
        request.setValue("JellyPlayerSwift/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }

        if http.statusCode == 404 {
            return try await searchLRCLib(title: title, artist: artist, duration: duration)
        }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }

        let decoded = try JSONDecoder().decode(LRCLibResponse.self, from: data)
        return FetchOutcome(syncedLyrics: decoded.syncedLyrics, plainLyrics: decoded.plainLyrics)
    }

    private func searchLRCLib(title: String, artist: String, duration: TimeInterval) async throws -> FetchOutcome {
        var comps = URLComponents(string: "https://lrclib.net/api/search")!
        comps.queryItems = [.init(name: "q", value: "\(artist) \(title)")]

        var request = URLRequest(url: comps.url!)
        request.setValue("JellyPlayerSwift/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        struct SearchItem: Decodable {
            let duration: Double?
            let syncedLyrics: String?
            let plainLyrics: String?
        }
        let items = try JSONDecoder().decode([SearchItem].self, from: data)

        let candidates = items.filter { $0.syncedLyrics != nil || $0.plainLyrics != nil }
        let best = candidates
            .filter { duration <= 0 || abs(($0.duration ?? 0) - duration) <= 3 }
            .sorted { ($0.syncedLyrics != nil ? 0 : 1) < ($1.syncedLyrics != nil ? 0 : 1) }
            .first

        return FetchOutcome(syncedLyrics: best?.syncedLyrics, plainLyrics: best?.plainLyrics)
    }

    private func makeResult(synced: String?, plain: String?) -> LyricsResult? {
        if let synced, case let lines = LRCParser.parse(synced), !lines.isEmpty {
            return LyricsResult(lines: lines, isSynced: true)
        }
        if let plain, !plain.isEmpty {
            let lines = plain.components(separatedBy: .newlines).map { LyricLine(time: 0, text: $0) }
            return LyricsResult(lines: lines, isSynced: false)
        }
        return nil
    }

    private func cacheURL(id: String) -> URL {
        let safe = id.replacingOccurrences(of: "/", with: "_")
        return cacheDirectory.appendingPathComponent("\(safe).json")
    }

    private func readCache(id: String) -> CacheEntry? {
        guard let data = try? Data(contentsOf: cacheURL(id: id)) else { return nil }
        return try? JSONDecoder().decode(CacheEntry.self, from: data)
    }

    private func writeCache(id: String, _ entry: CacheEntry) {
        guard let data = try? JSONEncoder().encode(entry) else { return }
        try? data.write(to: cacheURL(id: id), options: .atomic)
    }
}
