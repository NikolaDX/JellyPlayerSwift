//
//  MiniPlayerView.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/17/25.
//

import SwiftUI

struct MiniPlayerView: View {
    @State private var viewModel = ViewModel()
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    @State private var dragOffset: CGFloat = 0

    private let fullPlayerThreshold: CGFloat = -30
    private let miniPlayerDragLimit: CGFloat = 30

    private var isInline: Bool {
        placement == .inline
    }

    var body: some View {
        if let song = viewModel.currentSong {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    SongCover(song)
                        .frame(width: isInline ? 28 : 36, height: isInline ? 28 : 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(viewModel.title)
                            .font(isInline ? .subheadline.weight(.semibold) : .headline)
                            .lineLimit(1)
                        if !isInline {
                            Subheadline(viewModel.artist)
                                .font(.caption)
                        }
                    }
                }
                .accessibilityHidden(true)
                .offset(x: clamp(dragOffset, lower: -miniPlayerDragLimit, upper: miniPlayerDragLimit))

                Spacer(minLength: 0)

                ConditionalIconButton(
                    condition: viewModel.isPlaying,
                    trueLabel: Image(systemName: "pause.fill"),
                    falseLabel: Image(systemName: "play.fill")) {
                        viewModel.togglePlayPause()
                    }
                    .font(.title3)

                if !isInline {
                    Button {
                        viewModel.nextSong()
                    } label: {
                        Image(systemName: "forward.fill")
                    }
                    .font(.title3)
                    .accessibilityLabel("Next Song")
                }
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, isInline ? 10 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(viewModel.title) by \(viewModel.artist)")
            .accessibilityValue(viewModel.isPlaying ? "Playing" : "Paused")
            .accessibilityHint("Double tap to toggle play-pause. Swipe up to access actions.")
            .accessibilityActions {
                Button("Next Song") {
                    viewModel.nextSong()
                }

                Button("Previous Song") {
                    viewModel.previousSong()
                }

                Button("Full Music Player") {
                    viewModel.playbackService.presentation = .expanded
                }
            }
            .onTapGesture {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    viewModel.playbackService.presentation = .expanded
                }
            }
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        dragOffset = value.translation.width
                    }
                    .onEnded { value in
                        let horizontalAmount = value.translation.width
                        let verticalAmount = value.translation.height

                        if abs(horizontalAmount) > abs(verticalAmount) {
                            if horizontalAmount < -50 {
                                withAnimation(.easeInOut) {
                                    viewModel.nextSong()
                                }
                            } else if horizontalAmount > 50 {
                                withAnimation(.easeInOut) {
                                    viewModel.previousSong()
                                }
                            }
                        } else if verticalAmount < fullPlayerThreshold {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                viewModel.playbackService.presentation = .expanded
                            }
                        }

                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            dragOffset = 0
                        }
                    }
            )
        }
    }

    func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}
