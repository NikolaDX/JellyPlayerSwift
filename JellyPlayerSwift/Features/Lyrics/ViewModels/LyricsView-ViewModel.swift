//
//  LyricsViewModel.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 21. 9. 2026..
//

import Foundation

extension LyricsView {
    @Observable
    class ViewModel {
        enum State: Equatable {
            case loading
            case unavailable
            case loaded(LyricsResult)
        }

        var state: State = .loading
        var offset: TimeInterval = 0

        private let playbackService = PlaybackService.shared

        var currentSong: Song? { playbackService.currentSong }

        var activeIndex: Int? {
            guard case .loaded(let result) = state, result.isSynced else { return nil }
            let t = playbackService.currentTime + offset
            return Self.lastIndex(in: result.lines, atOrBefore: t)
        }

        func load() async {
            guard let song = currentSong else { state = .unavailable; return }
            state = .loading

            let duration = playbackService.duration
            let result = await LyricsService.shared.lyrics(for: song, duration: duration)

            guard song.Id == currentSong?.Id else { return }
            state = result.map { .loaded($0) } ?? .unavailable
        }

        func seek(to time: TimeInterval) {
            playbackService.seek(to: max(0, time - offset))
        }

        private static func lastIndex(in lines: [LyricLine], atOrBefore t: TimeInterval) -> Int? {
            var lo = 0, hi = lines.count - 1, result: Int? = nil
            while lo <= hi {
                let mid = (lo + hi) / 2
                if lines[mid].time <= t { result = mid; lo = mid + 1 } else { hi = mid - 1 }
            }
            return result
        }
    }
}
