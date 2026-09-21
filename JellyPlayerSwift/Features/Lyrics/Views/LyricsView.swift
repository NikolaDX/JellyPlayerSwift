//
//  LyricsView.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 21. 9. 2026..
//

import SwiftUI

struct LyricsView: View {
    let accentColor: Color

    @State private var viewModel = ViewModel()

    var body: some View {
        VStack {
            if let song = viewModel.currentSong {
                HStack {
                    LargeSongCover(song)
                        .frame(maxWidth: 100)
                        .clipShape(.rect(cornerRadius: 10))

                    VStack(alignment: .leading) {
                        Headline(song.Name)
                        Subheadline(song.Artists.joined(separator: ", "))
                    }

                    Spacer()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Current song: \(song.Name) by \(song.Artists.joined(separator: ", "))")
            }

            Group {
                switch viewModel.state {
                case .loading:
                    ProgressView()
                        .tint(accentColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .unavailable:
                    VStack(spacing: 8) {
                        Image(systemName: "text.quote").font(.largeTitle)
                        Text("No lyrics found").font(.headline)
                    }
                    .foregroundStyle(accentColor.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded(let result):
                    lyricsScroll(result)
                }
            }
        }
        .task(id: viewModel.currentSong?.Id) {
            await viewModel.load()
        }
    }

    @ViewBuilder
    private func lyricsScroll(_ result: LyricsResult) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(result.lines.enumerated()), id: \.element.id) { index, line in
                        let isActive = result.isSynced && index == viewModel.activeIndex
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .opacity(result.isSynced ? (isActive ? 1 : 0.4) : 0.9)
                            .scaleEffect(isActive ? 1.0 : 0.96, anchor: .leading)
                            .animation(.easeInOut(duration: 0.3), value: viewModel.activeIndex)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if result.isSynced { viewModel.seek(to: line.time) }
                            }
                            .id(index)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 60)
            }
            .onChange(of: viewModel.activeIndex) { _, newIndex in
                guard let newIndex else { return }
                withAnimation(.easeInOut(duration: 0.4)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
        .foregroundStyle(accentColor)
    }
}
#Preview {
    LyricsView(accentColor: .blue)
}
