//
//  PlayerNavigation.swift
//  JellyPlayerSwift
//

import Foundation

@Observable
final class PlayerNavigation {
    var selectedTab: AppTab = .home
    var destinations: [AppTab: PlayerDestination] = [:]

    func open(_ destination: PlayerDestination) {
        destinations[selectedTab] = destination
    }
}
