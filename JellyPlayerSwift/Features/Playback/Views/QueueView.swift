//
//  QueueView.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/20/25.
//

import SwiftUI

struct QueueView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PlayerNavigation.self) private var navigation: PlayerNavigation?

    @State private var viewModel = ViewModel()
    let accentColor: Color
    
    var body: some View {
        VStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(viewModel.queue.indices, id: \.self) { index in
                        QueueRow(
                            song: viewModel.queue[index],
                            songIndex: index,
                            currentIndex: viewModel.currentIndex
                        )
                        .listRowBackground(Color.clear)
                        .onTapGesture {
                            viewModel.playSong(songIndex: index)
                        }
                        .deleteDisabled(index == viewModel.currentIndex)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Song: \(viewModel.queue[index].Name) by \(viewModel.queue[index].Artists.joined(separator: ", "))")
                        .accessibilityHint("Double-tap to play")
                        .accessibilityAddTraits(.isButton)
                        .contextMenu {
                            ContextButton(isDestructive: true, text: "Remove from queue", systemImage: "trash") {
                                viewModel.removeFromQueue(index: index)
                            }
                            .accessibilityHint("Remove this song from queue")

                            SongNavigationButtons(song: viewModel.queue[index]) { destination in
                                navigation?.open(destination)
                                dismiss()
                            }
                        }
                    }
                    .onDelete { indexSet in
                        if !indexSet.contains(viewModel.currentIndex) {
                            withAnimation {
                                viewModel.removeAtIndexes(indexSet)
                            }
                        }
                    }
                    .onMove { source, destination in
                        withAnimation {
                            viewModel.moveQueueItems(from: source, to: destination)
                        }
                    }
                    
                    NiceIconButton(
                        viewModel.isLoadingRecommendations
                        ? "Generating recommendations..."
                        : "Add recommended songs",
                        buttonImage: "plus"
                    ) {
                        Task {
                            await viewModel.addRecommended()
                        }
                    }
                    .foregroundStyle(accentColor)
                    .disabled(viewModel.isLoadingRecommendations)
                    .listRowBackground(Color.clear)
                    .accessibilityLabel(
                        viewModel.isLoadingRecommendations
                        ? "Generating recommendations"
                        : "Add recommended songs"
                    )
                    .accessibilityHint(
                        viewModel.isLoadingRecommendations
                        ? "Please wait while recommendations are generated"
                        : "Double-tap to add recommended songs to the queue"
                    )
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .onChange(of: viewModel.currentIndex) {
                    withAnimation {
                        proxy.scrollTo(viewModel.currentIndex, anchor: .center)
                    }
                }
                .onAppear {
                    proxy.scrollTo(viewModel.currentIndex, anchor: .center)
                }
            }
        }
        .alert("Recommendations unavailable",
               isPresented: Binding(
                get: { viewModel.recommendationError != nil },
                set: { if !$0 { viewModel.recommendationError = nil } }
               )
        ) {
            Button("OK") {}
        } message: {
            Text(viewModel.recommendationError?.localizedDescription ?? "")
        }
    }
}

//#Preview {
//    QueueView()
//}
