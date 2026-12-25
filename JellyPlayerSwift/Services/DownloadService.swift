//
//  DownloadService.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/24/25.
//
import Foundation
import UIKit

class DownloadService: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DownloadService()

    @Published var isDownloading = false
    @Published var averageDownloadProgress: Double = 0.0
    @Published private(set) var downloads: [Song] = []

    private let backgroundSessionIdentifier: String = "com.nikoladx.jellyPlayer.backgroundDownloadSession"
    private lazy var backgroundSession: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: backgroundSessionIdentifier)
        return URLSession(configuration: configuration, delegate: self, delegateQueue: delegateQueue)
    }()
    private let delegateQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    private let fileManager: FileManager = .default
    private let lock = NSLock()
    private var audioFiles: [String: URL] = [:]
    private var coverFiles: [String: URL] = [:]
    private var activeSongIds: Set<String> = []
    private let coverCache = NSCache<NSString, UIImage>()

    private var downloadProgress: [String: Double] = [:]
    private var completionHandlers: [String: () -> Void] = [:]

    private let metadataFileName = "song.json"
    private let audioFilePrefix = "audio"
    private let coverFilePrefix = "cover"

    private override init() {
        super.init()
        migrateLegacyDownloads()
        loadDownloads()
        restorePendingDownloads()
    }

    var downloadsDirectory: URL {
        documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }

    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func directory(for songId: String) -> URL {
        downloadsDirectory.appendingPathComponent(songId, isDirectory: true)
    }

    private func metadataURL(for songId: String) -> URL {
        directory(for: songId).appendingPathComponent(metadataFileName)
    }

    func localAudioURL(for songId: String) -> URL? {
        lock.withLock { audioFiles[songId] }
    }

    func isDownloaded(_ songId: String) -> Bool {
        localAudioURL(for: songId) != nil
    }

    func isDownloading(_ songId: String) -> Bool {
        lock.withLock { activeSongIds.contains(songId) }
    }

    func coverImage(for songId: String) -> UIImage? {
        if let cached = coverCache.object(forKey: songId as NSString) {
            return cached
        }
        guard let url = lock.withLock({ coverFiles[songId] }),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        coverCache.setObject(image, forKey: songId as NSString)
        return image
    }

    func getDownloadProgress(for song: Song) -> Double? {
        downloadProgress[song.Id]
    }

    func downloadSong(_ song: Song) {
        guard !isDownloaded(song.Id), let downloadURL = song.downloadURL else { return }

        let inserted = lock.withLock { activeSongIds.insert(song.Id).inserted }
        guard inserted else { return }

        do {
            try writeMetadata(song)
        } catch {
            print("Error preparing download: \(error.localizedDescription)")
            lock.withLock { _ = activeSongIds.remove(song.Id) }
            return
        }

        let task = backgroundSession.downloadTask(with: downloadURL)
        task.taskDescription = song.Id
        task.resume()

        Task { @MainActor in
            self.downloadProgress[song.Id] = 0
            self.isDownloading = true
            self.updateAverageProgress()
        }

        Task {
            await downloadCover(for: song)
        }
    }

    func removeDownload(_ download: Song) {
        let folder = directory(for: download.Id)
        do {
            if fileManager.fileExists(atPath: folder.path) {
                try fileManager.removeItem(at: folder)
            }
        } catch {
            print("Error removing download: \(error.localizedDescription)")
            return
        }
        lock.withLock {
            audioFiles[download.Id] = nil
            coverFiles[download.Id] = nil
        }
        coverCache.removeObject(forKey: download.Id as NSString)
        downloads.removeAll { $0.Id == download.Id }
    }

    private func downloadCover(for song: Song) async {
        guard let coverUrl = song.coverUrl else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: coverUrl)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  UIImage(data: data) != nil else { return }

            let folder = directory(for: song.Id)
            guard fileManager.fileExists(atPath: folder.path) else { return }

            let destination = folder.appendingPathComponent("\(coverFilePrefix).\(imageFileExtension(from: http.mimeType))")
            try data.write(to: destination, options: .atomic)
            lock.withLock { coverFiles[song.Id] = destination }

            await MainActor.run {
                self.objectWillChange.send()
            }
        } catch {
            print("Error downloading cover: \(error.localizedDescription)")
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let songId = downloadTask.taskDescription,
              let response = downloadTask.response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode),
              let song = readMetadata(for: songId) else { return }

        let fileExtension = getFileExtension(from: response.mimeType ?? "audio/mpeg")
        let destination = directory(for: songId).appendingPathComponent("\(audioFilePrefix).\(fileExtension)")

        do {
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: location, to: destination)
        } catch {
            print("Error moving downloaded file: \(error.localizedDescription)")
            return
        }

        lock.withLock { audioFiles[songId] = destination }

        Task { @MainActor in
            self.downloads.removeAll { $0.Id == songId }
            self.downloads.append(song)
        }

        if lock.withLock({ coverFiles[songId] }) == nil {
            Task {
                await downloadCover(for: song)
            }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let songId = downloadTask.taskDescription, totalBytesExpectedToWrite > 0 else { return }
        let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in
            guard self.downloadProgress[songId] != nil else { return }
            self.downloadProgress[songId] = progress
            self.updateAverageProgress()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let songId = task.taskDescription else { return }

        if let error {
            print("Download failed: \(error.localizedDescription)")
        }

        if !isDownloaded(songId) {
            try? fileManager.removeItem(at: directory(for: songId))
            lock.withLock { coverFiles[songId] = nil }
            coverCache.removeObject(forKey: songId as NSString)
        }

        let hasActiveDownloads = lock.withLock {
            activeSongIds.remove(songId)
            return !activeSongIds.isEmpty
        }

        Task { @MainActor in
            self.downloadProgress[songId] = nil
            self.isDownloading = hasActiveDownloads
            self.updateAverageProgress()
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        guard let identifier = session.configuration.identifier else { return }
        Task { @MainActor in
            self.callCompletionHandler(identifier: identifier)
        }
    }

    func setCompletionHandler(identifier: String, completionHandler: (() -> Void)?) {
        completionHandlers[identifier] = completionHandler
    }

    func callCompletionHandler(identifier: String) {
        completionHandlers.removeValue(forKey: identifier)?()
    }

    @MainActor
    private func updateAverageProgress() {
        averageDownloadProgress = downloadProgress.isEmpty
            ? 0
            : downloadProgress.values.reduce(0, +) / Double(downloadProgress.count)
    }

    private func writeMetadata(_ song: Song) throws {
        try fileManager.createDirectory(at: directory(for: song.Id), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(song)
        try data.write(to: metadataURL(for: song.Id), options: .atomic)
    }

    private func readMetadata(for songId: String) -> Song? {
        guard let data = try? Data(contentsOf: metadataURL(for: songId)) else { return nil }
        return try? JSONDecoder().decode(Song.self, from: data)
    }

    private func file(withPrefix prefix: String, in folder: URL) -> URL? {
        let contents = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return contents.first { $0.deletingPathExtension().lastPathComponent == prefix }
    }

    private func loadDownloads() {
        try? fileManager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)

        let folders = (try? fileManager.contentsOfDirectory(
            at: downloadsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: .skipsHiddenFiles
        )) ?? []

        var loaded: [(song: Song, date: Date)] = []
        var audio: [String: URL] = [:]
        var covers: [String: URL] = [:]

        for folder in folders {
            let songId = folder.lastPathComponent
            guard let audioURL = file(withPrefix: audioFilePrefix, in: folder),
                  let song = readMetadata(for: songId) else { continue }

            audio[songId] = audioURL
            covers[songId] = file(withPrefix: coverFilePrefix, in: folder)

            let date = (try? audioURL.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            loaded.append((song, date))
        }

        lock.withLock {
            audioFiles = audio
            coverFiles = covers
        }
        downloads = loaded.sorted { $0.date < $1.date }.map(\.song)
    }

    private func restorePendingDownloads() {
        backgroundSession.getAllTasks { [weak self] tasks in
            guard let self else { return }
            let pendingIds = Set(tasks.filter { $0.state != .completed }.compactMap(\.taskDescription))

            self.lock.withLock { self.activeSongIds.formUnion(pendingIds) }

            let folders = (try? fileManager.contentsOfDirectory(at: downloadsDirectory, includingPropertiesForKeys: nil)) ?? []
            for folder in folders where !isDownloaded(folder.lastPathComponent) && !self.isDownloading(folder.lastPathComponent) {
                try? fileManager.removeItem(at: folder)
            }

            guard !pendingIds.isEmpty else { return }
            Task { @MainActor in
                for songId in pendingIds where self.downloadProgress[songId] == nil {
                    self.downloadProgress[songId] = 0
                }
                self.isDownloading = true
                self.updateAverageProgress()
            }
        }
    }

    private struct LegacyDownload: Decodable {
        let song: Song
        let coverImageData: Data?

        enum CodingKeys: String, CodingKey {
            case coverImageData
        }

        init(from decoder: Decoder) throws {
            song = try Song(from: decoder)
            coverImageData = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Data.self, forKey: .coverImageData)
        }
    }

    private func migrateLegacyDownloads() {
        let legacyIndex = documentsDirectory.appendingPathComponent("downloads.json")
        guard fileManager.fileExists(atPath: legacyIndex.path) else { return }

        defer { try? fileManager.removeItem(at: legacyIndex) }

        guard let data = try? Data(contentsOf: legacyIndex),
              let legacyDownloads = try? JSONDecoder().decode([LegacyDownload].self, from: data) else { return }

        let documentFiles = (try? fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: nil)) ?? []

        for legacy in legacyDownloads {
            let songId = legacy.song.Id
            guard let audioURL = documentFiles.first(where: { $0.deletingPathExtension().lastPathComponent == songId }) else { continue }

            do {
                try writeMetadata(legacy.song)
                let folder = directory(for: songId)
                let audioDestination = folder.appendingPathComponent("\(audioFilePrefix).\(audioURL.pathExtension)")
                if fileManager.fileExists(atPath: audioDestination.path) {
                    try fileManager.removeItem(at: audioDestination)
                }
                try fileManager.moveItem(at: audioURL, to: audioDestination)
                if let coverData = legacy.coverImageData {
                    try coverData.write(to: folder.appendingPathComponent("\(coverFilePrefix).png"), options: .atomic)
                }
            } catch {
                print("Error migrating download \(songId): \(error.localizedDescription)")
            }
        }
    }

    func getFileExtension(from rawMimeType: String) -> String {
        let mimeType = rawMimeType.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespaces).lowercased() ?? rawMimeType.lowercased()

        switch mimeType {
        case "audio/mpeg", "audio/mp3":
            return "mp3"
        case "audio/aac":
            return "aac"
        case "audio/x-m4a", "audio/m4a", "audio/mp4":
            return "m4a"
        case "audio/wav", "audio/x-wav":
            return "wav"
        case "audio/ogg", "application/ogg":
            return "ogg"
        case "audio/flac", "audio/x-flac":
            return "flac"
        case "audio/opus":
            return "opus"
        default:
            return "mp3"
        }
    }

    private func imageFileExtension(from mimeType: String?) -> String {
        switch mimeType?.lowercased() {
        case "image/png":
            return "png"
        case "image/webp":
            return "webp"
        default:
            return "jpg"
        }
    }
}
