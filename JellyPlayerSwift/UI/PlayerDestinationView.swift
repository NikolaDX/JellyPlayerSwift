//
//  PlayerDestinationView.swift
//  JellyPlayerSwift
//

import SwiftUI

struct PlayerDestinationView: View {
    let destination: PlayerDestination

    var body: some View {
        switch destination {
        case .album(let album):
            AlbumTracksView(album: album)
        case .artist(let artist):
            ArtistDetailsView(artist: artist)
        }
    }
}

extension View {
    func songDestination(_ destination: Binding<PlayerDestination?>) -> some View {
        navigationDestination(item: destination) { destination in
            PlayerDestinationView(destination: destination)
        }
    }
}
