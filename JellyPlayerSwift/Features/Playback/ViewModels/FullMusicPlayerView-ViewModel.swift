//
//  FullMusicPlayerView-ViewModel.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/18/25.
//

import Foundation
import SwiftUI

enum PanelMode { case player, queue, lyrics }

extension FullMusicPlayerView {
    @Observable
    class ViewModel {
        var panel: PanelMode = .player

        var showingQueue: Bool { panel == .queue }
        var showingLyrics: Bool { panel == .lyrics }
        
        var playbackService = PlaybackService.shared
        var sliderTime: Double = 0
        var isEditing: Bool = false
        var coverDominantColor: Color = .black
        
        var currentSong: Song? {
            playbackService.currentSong
        }
        
        var coverUrl: URL? {
            playbackService.currentSong?.coverUrl
        }
        
        var isFavorite: Bool {
            LibraryService.shared.isFavorite(songId: currentSong?.Id ?? "")
        }

        
        func updateDominantColor() {
            if let image = currentSong?.coverImage {
                coverDominantColor = image.dominantColor()
            } else {
                guard let url = coverUrl else { return }
                
                ArtworkService().fetchArtwork(url: url) { [weak self] image in
                    guard let self = self, let image = image else { return }
                    self.coverDominantColor = image.dominantColor()
                }
            }
        }
        
        var title: String {
            playbackService.currentSong?.Name ?? ""
        }
        
        var artist: String {
            if let song = playbackService.currentSong {
                return song.Artists.isEmpty ? "Unkown Artist" : song.Artists.joined(separator: ", ")
            } else  {
                return "Unknown Artist"
            }
        }
        
        var album: String {
            if let song = playbackService.currentSong {
                return song.Album ?? "Unknown Album"
            } else {
                return "Unknown Album"
            }
        }
        
        var isPlaying: Bool {
            playbackService.isPlaying
        }
        
        var isBuffering: Bool {
            playbackService.isBuffering
        }
        
        var duration: Double {
            playbackService.duration
        }
        
        var formattedDuration: String {
            formatTime(duration)
        }
        
        var currentTime: Double {
            playbackService.currentTime
        }
        
        var formattedCurrentTime: String {
            formatTime(sliderTime)
        }
        
        init() {
            sliderTime = currentTime
            updateDominantColor()
        }
        
        func togglePlayPause() {
            playbackService.togglePlayPause()
        }
        
        func nextSong() {
            playbackService.next()
        }
        
        func previousSong() {
            playbackService.previous()
        }
        
        func seek(to time: Double) {
            playbackService.seek(to: time)
        }
        
        /// Quick spring for switching between player, lyrics and queue panels.
        private let panelAnimation: Animation = .easeInOut(duration: 0.25)

        func toggleQueue() {
            withAnimation(panelAnimation) { panel = (panel == .queue) ? .player : .queue }
        }

        func toggleLyrics() {
            withAnimation(panelAnimation) { panel = (panel == .lyrics) ? .player : .lyrics }
        }
        
        func shuffleQueue() {
            withAnimation {
                playbackService.shuffleQueue()
            }
        }
        
        func toggleFavorite() {
            if let song = currentSong {
                let favoritesService = FavoritesService()
                if isFavorite {
                    Task { @MainActor in
                        await favoritesService.removeFromFavorites(song: song)
                    }
                } else {
                    Task { @MainActor in
                        await favoritesService.addSongToFavorites(song: song)
                    }
                }
            }
        }
        
        func formatTime(_ time: Double) -> String {
            let minutes = Int(time) / 60
            let seconds = Int(time) % 60
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
}
