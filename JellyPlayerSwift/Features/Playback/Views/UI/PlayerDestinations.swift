//
//  PlayerDestinations.swift
//  JellyPlayerSwift
//

import SwiftUI

struct PlayerDestinations: ViewModifier {
    @Environment(PlayerNavigation.self) private var navigation: PlayerNavigation?

    let tab: AppTab

    func body(content: Content) -> some View {
        if let navigation {
            content.songDestination(destination(in: navigation))
        } else {
            content
        }
    }

    private func destination(in navigation: PlayerNavigation) -> Binding<PlayerDestination?> {
        Binding(
            get: { navigation.destinations[tab] },
            set: { navigation.destinations[tab] = $0 }
        )
    }
}

extension View {
    func playerDestinations(for tab: AppTab) -> some View {
        modifier(PlayerDestinations(tab: tab))
    }
}
