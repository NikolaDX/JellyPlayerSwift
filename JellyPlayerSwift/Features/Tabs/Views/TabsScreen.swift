//
//  TabView.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/22/25.
//

import SwiftUI

struct TabsScreen: View {
    @State private var playbackService = PlaybackService.shared
    @State private var navigation = PlayerNavigation()
    @Namespace private var playerNamespace

    private var showsMiniPlayer: Bool {
        playbackService.presentation != .hidden && playbackService.currentSong != nil
    }

    private var isPlayerExpanded: Binding<Bool> {
        Binding(
            get: { playbackService.presentation == .expanded },
            set: { isExpanded in
                if !isExpanded && playbackService.presentation == .expanded {
                    playbackService.presentation = .mini
                }
            }
        )
    }

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeScreenView()
            }
            
            Tab("Library", systemImage: "music.note", value: AppTab.library) {
                LibraryView()
            }
            
            Tab("Settings", systemImage: "gear", value: AppTab.settings) {
                SettingsView()
            }
            
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .environment(navigation)
        .tabViewSearchActivation(.searchTabSelection)
        .tabBarMinimizeBehavior(playbackService.currentSong != nil ? .onScrollDown : .never)
        .modifier(MiniPlayerAccessory(isEnabled: showsMiniPlayer, namespace: playerNamespace))
        .fullScreenCover(isPresented: isPlayerExpanded) {
            FullMusicPlayerView()
                .environment(navigation)
                .navigationTransition(.zoom(sourceID: MiniPlayerAccessory.transitionID, in: playerNamespace))
        }
    }
}

private struct MiniPlayerAccessory: ViewModifier {
    static let transitionID = "miniPlayer"

    let isEnabled: Bool
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled) {
                miniPlayer
            }
        } else {
            content.tabViewBottomAccessory {
                miniPlayer
            }
        }
    }

    private var miniPlayer: some View {
        MiniPlayerView()
            .matchedTransitionSource(id: Self.transitionID, in: namespace)
    }
}

#Preview {
    TabsScreen()
}
