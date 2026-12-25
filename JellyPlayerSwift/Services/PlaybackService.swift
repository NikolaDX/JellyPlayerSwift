//
//  PlaybackService.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/17/25.
//

import AVFoundation
import Foundation
import MediaPlayer
import SwiftUI

enum RepeatMode: String, CaseIterable {
    case none = "Never repeat"
    case repeatAll = "Repeat All"
    case repeatOne = "Repeat Once"

    var accessibilityLabelKey: LocalizedStringKey {
        switch self {
        case .none:
            return "Never repeat"
        case .repeatAll:
            return "Repeat All"
        case .repeatOne:
            return "Repeat One"
        }
    }
}

@Observable
final class PlaybackService {
    static let shared = PlaybackService()

    var currentSong: Song? {
        didSet {
            if currentSong == nil {
                presentation = .hidden
            } else if presentation == .hidden {
                presentation = .mini
            }
        }
    }

    var isPlaying = false
    var isBuffering = false
    var currentTime: Double = 0
    var presentation: PlaybackPresentation = .hidden

    var duration: Double {
        if let seconds = player.currentItem?.duration.seconds, seconds.isFinite {
            return seconds
        }
        return Double(currentSong?.durationInSeconds ?? 0)
    }

    private var queue: [Song] = []
    private var currentIndex = 0
    private var queueShuffled = false
    private var repeatMode = RepeatMode(rawValue: UserDefaults.standard.string(forKey: repeatKey) ?? "") ?? .none

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var defaultQueue: [Song] = []
    @ObservationIgnored private var isShuffleEnabled = true
    @ObservationIgnored private var preloadedItem: (songId: String, item: AVPlayerItem, isLocal: Bool)?
    @ObservationIgnored private var isCurrentItemLocal = false
    @ObservationIgnored private var lastPlayRequest = Date.distantPast
    @ObservationIgnored private var pendingStartTime: Double?
    @ObservationIgnored private var itemStatusObserver: NSKeyValueObservation?
    @ObservationIgnored private var timeControlObserver: NSKeyValueObservation?
    @ObservationIgnored private var timeObserverToken: Any?
    @ObservationIgnored private var notificationTokens: [NSObjectProtocol] = []
    @ObservationIgnored private var nowPlayingArtwork: (songId: String, artwork: MPMediaItemArtwork)?
    @ObservationIgnored private let playSongDebouncer = DebounceService(delay: 0.2)
    @ObservationIgnored private let artworkService = ArtworkService()

    private init() {
        setupAudioSession()
        setupPlayerObservers()
        setupNotifications()
        setupRemoteControls()
        restoreState()
    }

    // MARK: - Setup

    private func setupAudioSession() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playback, mode: .default)
        } catch {
            print(error.localizedDescription)
            return
        }
        if #available(iOS 27.0, *) {
            audioSession.activate { _, error in
                if let error {
                    print(error.localizedDescription)
                }
            }
        } else {
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try audioSession.setActive(true)
                } catch {
                    print(error.localizedDescription)
                }
            }
        }
    }

    private func setupPlayerObservers() {
        timeObserverToken = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self, self.pendingStartTime == nil, time.seconds.isFinite else { return }
            self.currentTime = time.seconds
        }

        timeControlObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            DispatchQueue.main.async {
                self?.isBuffering = isBuffering
            }
        }
    }

    private func setupNotifications() {
        let center = NotificationCenter.default
        notificationTokens = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] notification in
                guard let self, (notification.object as? AVPlayerItem) === self.player.currentItem else { return }
                self.onSongEnded()
            },
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.saveState()
            },
            center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
                self?.saveState()
            }
        ]
    }

    private func setupRemoteControls() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.addTarget { [weak self] _ in
            self?.play()
            return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let self, let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self.seek(to: event.positionTime)
            return .success
        }

        commandCenter.changeShuffleModeCommand.isEnabled = true
        commandCenter.changeShuffleModeCommand.addTarget { [weak self] event in
            guard let self, let event = event as? MPChangeShuffleModeCommandEvent else { return .commandFailed }
            let wantsShuffle = event.shuffleType == .items || event.shuffleType == .collections
            if wantsShuffle != self.queueShuffled {
                self.shuffleQueue()
            }
            return .success
        }

        commandCenter.changeRepeatModeCommand.isEnabled = true
        commandCenter.changeRepeatModeCommand.addTarget { [weak self] event in
            guard let self, let event = event as? MPChangeRepeatModeCommandEvent else { return .commandFailed }
            switch event.repeatType {
            case .off: self.setRepeatMode(.none)
            case .one: self.setRepeatMode(.repeatOne)
            case .all: self.setRepeatMode(.repeatAll)
            default: break
            }
            return .success
        }
    }

    // MARK: - State persistence

    private struct SavedQueue: Codable {
        let queue: [Song]
        let defaultQueue: [Song]
        let currentIndex: Int
        let isShuffled: Bool
    }

    private func restoreState() {
        guard let data = UserDefaults.standard.data(forKey: lastQueueKey),
              let saved = try? JSONDecoder().decode(SavedQueue.self, from: data),
              saved.queue.indices.contains(saved.currentIndex) else { return }

        let covers = Dictionary(
            DownloadService.shared.downloads.map { ($0.Id, $0.coverImageData) },
            uniquingKeysWith: { first, _ in first }
        )
        let withCover = { (song: Song) -> Song in
            var song = song
            song.coverImageData = covers[song.Id] ?? nil
            return song
        }

        queue = saved.queue.map(withCover)
        defaultQueue = saved.defaultQueue.map(withCover)
        currentIndex = saved.currentIndex
        queueShuffled = saved.isShuffled
        currentTime = UserDefaults.standard.double(forKey: lastPlaybackPositionKey)
        currentSong = queue[currentIndex]
        updateRemoteCommandCenterState()
    }

    private func saveState() {
        guard currentSong != nil else { return }

        let withoutCover = { (song: Song) -> Song in
            var song = song
            song.coverImageData = nil
            return song
        }
        let saved = SavedQueue(
            queue: queue.map(withoutCover),
            defaultQueue: defaultQueue.map(withoutCover),
            currentIndex: currentIndex,
            isShuffled: queueShuffled
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: lastQueueKey)
        }
        UserDefaults.standard.set(currentTime, forKey: lastPlaybackPositionKey)
    }

    // MARK: - Loading songs

    private func playSong(_ song: Song, startTime: Double = 0) {
        isShuffleEnabled = false
        AudioAnalysisService.shared.finalizeAndSave()

        if let current = currentSong, player.currentItem != nil {
            let percentListened = duration > 0 ? min(currentTime / duration, 1.0) : 1.0
            NotificationCenter.default.post(
                name: .songPlaybackFinished,
                object: FinishedPlayback(song: current, percentListened: percentListened)
            )
        }

        let now = Date.now
        defer { lastPlayRequest = now }
        if now.timeIntervalSince(lastPlayRequest) > 0.3 {
            load(song, startTime: startTime)
        } else {
            playSongDebouncer.run { [weak self] in
                self?.load(song, startTime: startTime)
            }
        }
    }

    private func load(_ song: Song, startTime: Double) {
        let item: AVPlayerItem
        if let preloaded = preloadedItem, preloaded.songId == song.Id {
            item = preloaded.item
            isCurrentItemLocal = preloaded.isLocal
        } else if let newItem = makePlayerItem(for: song) {
            item = newItem.item
            isCurrentItemLocal = newItem.isLocal
        } else {
            return
        }
        preloadedItem = nil

        player.replaceCurrentItem(with: item)
        AudioAnalysisService.shared.attachTap(to: item, for: song)

        pendingStartTime = startTime > 0 ? startTime : nil
        if pendingStartTime == nil {
            player.play()
        }

        currentSong = song
        currentTime = startTime
        isPlaying = true
        updateNowPlayingInfo()

        observeReadiness(of: item)
    }

    private func observeReadiness(of item: AVPlayerItem) {
        itemStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            guard item.status == .readyToPlay else { return }
            DispatchQueue.main.async {
                self?.itemDidBecomeReady()
            }
        }
    }

    private func itemDidBecomeReady() {
        itemStatusObserver = nil
        isShuffleEnabled = true

        if let startTime = pendingStartTime {
            player.seek(to: cmTime(startTime), toleranceBefore: seekTolerance, toleranceAfter: seekTolerance) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pendingStartTime = nil
                    if self.isPlaying {
                        self.player.play()
                    }
                    self.updateNowPlayingInfo()
                }
            }
        } else {
            updateNowPlayingInfo()
        }
        preloadNext()
    }

    private func makePlayerItem(for song: Song) -> (item: AVPlayerItem, isLocal: Bool)? {
        let localUrl = song.localFilePath
        guard let url = localUrl ?? song.streamUrl else { return nil }

        let isLocal = localUrl != nil
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: isLocal])
        let item = AVPlayerItem(asset: asset)
        if !isLocal {
            item.preferredForwardBufferDuration = 15
        }
        return (item, isLocal)
    }

    private func preloadNext() {
        guard !queue.isEmpty else { return }
        let nextSong = queue[(currentIndex + 1) % queue.count]
        guard preloadedItem?.songId != nextSong.Id, let next = makePlayerItem(for: nextSong) else { return }
        preloadedItem = (nextSong.Id, next.item, next.isLocal)
    }

    private var seekTolerance: CMTime {
        isCurrentItemLocal ? .zero : cmTime(0.5)
    }

    private func cmTime(_ seconds: Double) -> CMTime {
        CMTimeMakeWithSeconds(seconds, preferredTimescale: 600)
    }

    // MARK: - Now playing info

    private func updateNowPlayingInfo() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.Name,
            MPMediaItemPropertyArtist: song.Artists.joined(separator: ", "),
            MPMediaItemPropertyAlbumTitle: song.albumName,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: pendingStartTime ?? currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: currentIndex,
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.count
        ]

        if let cached = nowPlayingArtwork, cached.songId == song.Id {
            info[MPMediaItemPropertyArtwork] = cached.artwork
        } else if let image = song.coverImage {
            cacheArtwork(image, for: song.Id, in: &info)
        } else if let coverUrl = song.coverUrl {
            artworkService.fetchArtwork(url: coverUrl) { [weak self] image in
                guard let self, let image, self.currentSong?.Id == song.Id else { return }
                var updatedInfo = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? info
                self.cacheArtwork(image, for: song.Id, in: &updatedInfo)
                MPNowPlayingInfoCenter.default().nowPlayingInfo = updatedInfo
            }
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func cacheArtwork(_ image: UIImage, for songId: String, in info: inout [String: Any]) {
        let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        nowPlayingArtwork = (songId, artwork)
        info[MPMediaItemPropertyArtwork] = artwork
    }

    private func updateRemoteCommandCenterState() {
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.changeShuffleModeCommand.currentShuffleType = queueShuffled ? .items : .off
        switch repeatMode {
        case .none: commandCenter.changeRepeatModeCommand.currentRepeatType = .off
        case .repeatAll: commandCenter.changeRepeatModeCommand.currentRepeatType = .all
        case .repeatOne: commandCenter.changeRepeatModeCommand.currentRepeatType = .one
        }
    }

    // MARK: - Queue

    func getQueue() -> [Song] {
        queue
    }

    func getCurrentIndex() -> Int {
        currentIndex
    }

    func getQueueShuffled() -> Bool {
        queueShuffled
    }

    func playAndBuildQueue(_ song: Song, songsToPlay: [Song]) {
        guard !songsToPlay.isEmpty else { return }
        queue = songsToPlay
        defaultQueue = songsToPlay
        currentIndex = songsToPlay.firstIndex { $0.Id == song.Id } ?? 0
        preloadedItem = nil
        playSong(queue[currentIndex])
    }

    func playAtIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        preloadedItem = nil
        playSong(queue[index])
    }

    func removeFromQueue(at index: Int) {
        guard index != currentIndex, queue.indices.contains(index) else { return }
        let removedId = queue.remove(at: index).Id
        defaultQueue.removeAll { $0.Id == removedId }
        if index < currentIndex {
            currentIndex -= 1
        }
        preloadedItem = nil
    }

    func addToQueue(songs: [Song]) {
        queue += songs
        defaultQueue += songs
        if preloadedItem == nil {
            preloadNext()
        }
    }

    func moveSong(from source: IndexSet, to destination: Int) {
        guard let sourceIndex = source.first else { return }
        queue.move(fromOffsets: source, toOffset: destination)

        if sourceIndex == currentIndex {
            currentIndex = destination > sourceIndex ? destination - 1 : destination
        } else if sourceIndex < currentIndex && destination > currentIndex {
            currentIndex -= 1
        } else if sourceIndex > currentIndex && destination <= currentIndex {
            currentIndex += 1
        }
        preloadedItem = nil
    }

    func shuffleQueue() {
        guard isShuffleEnabled else { return }
        queueShuffled.toggle()
        preloadedItem = nil

        let currentId = currentSong?.Id
        if queueShuffled {
            defaultQueue = queue
            queue = (try? RecommendationService.shared.smartShuffle(songs: queue, currentSong: currentSong)) ?? queue.shuffled()
            if let index = queue.firstIndex(where: { $0.Id == currentId }) {
                queue.swapAt(0, index)
                currentIndex = 0
            }
        } else if !defaultQueue.isEmpty {
            queue = defaultQueue
            if let index = queue.firstIndex(where: { $0.Id == currentId }) {
                currentIndex = index
            }
        }

        updateRemoteCommandCenterState()
        preloadNext()
    }

    // MARK: - Repeat mode

    func getRepeatMode() -> RepeatMode {
        repeatMode
    }

    func changeQueueMode() {
        let allCases = RepeatMode.allCases
        let index = allCases.firstIndex(of: repeatMode) ?? 0
        setRepeatMode(allCases[(index + 1) % allCases.count])
    }

    private func setRepeatMode(_ mode: RepeatMode) {
        repeatMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: repeatKey)
        updateRemoteCommandCenterState()
    }

    // MARK: - Transport

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func play() {
        if player.currentItem == nil, let song = currentSong {
            playSong(song, startTime: currentTime)
            return
        }
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
        if UIApplication.shared.applicationState != .active {
            saveState()
        }
    }

    func next() {
        guard !queue.isEmpty else { return }
        currentIndex = (currentIndex + 1) % queue.count
        playSong(queue[currentIndex])
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 5 {
            seek(to: 0)
        } else {
            currentIndex = (currentIndex - 1 + queue.count) % queue.count
            playSong(queue[currentIndex])
        }
    }

    private func onSongEnded() {
        pause()
        switch repeatMode {
        case .none:
            if currentIndex != queue.count - 1 {
                next()
            }
        case .repeatAll:
            next()
        case .repeatOne:
            playAtIndex(currentIndex)
        }
    }

    func seek(to time: Double) {
        guard player.currentItem != nil, pendingStartTime == nil else {
            if pendingStartTime != nil {
                pendingStartTime = time
            }
            currentTime = time
            return
        }

        player.currentItem?.cancelPendingSeeks()
        player.seek(to: cmTime(time), toleranceBefore: seekTolerance, toleranceAfter: seekTolerance) { [weak self] finished in
            guard finished else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.currentTime = time
                if self.isPlaying {
                    self.player.play()
                }
                self.updateNowPlayingInfo()
            }
        }
    }
}
