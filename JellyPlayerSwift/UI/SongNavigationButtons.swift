//
//  SongNavigationButtons.swift
//  JellyPlayerSwift
//

import SwiftUI

struct SongNavigationButtons: View {
    let song: Song
    var showsAlbum = true
    let onSelect: (PlayerDestination) -> Void

    var body: some View {
        let library = LibraryService.shared
        let artists = library.artists(for: song)

        if showsAlbum, let album = library.album(for: song) {
            Button("Go to Album", systemImage: "square.stack") {
                onSelect(.album(album))
            }
        }

        ForEach(artists, id: \.Id) { artist in
            Button(
                artists.count > 1 ? "Go to \(artist.Name)" : "Go to Artist",
                systemImage: "music.microphone"
            ) {
                onSelect(.artist(artist))
            }
        }
    }
}
