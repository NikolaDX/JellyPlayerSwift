//
//  SpinningVinyl.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/18/25.
//

import SwiftUI

struct SpinningVinyl: View {
    let song: Song
    let isPlaying: Bool
    @Binding var currentTime: Double
    @Binding var isScrubbing: Bool

    private enum Motion {
        case spinning, decelerating, stopped
    }

    @State private var baseAngle: Double = 0
    @State private var anchorDate: Date = .now
    @State private var motion: Motion = .stopped

    @State private var scrubOffset: Double = 0
    @State private var scrubStartTime: Double = 0

    private let spinSpeed: Double = 20
    private let decayRate: Double = 2
    private let decelerationDuration: Double = 2.5
    private let scrubDegreesPerSecond: Double = 3

    var body: some View {
        TimelineView(.animation(paused: motion == .stopped)) { context in
            VinylDisc(song: song)
                .equatable()
                .rotationEffect(.degrees(angle(at: context.date) + scrubOffset))
        }
        .onAppear {
            if isPlaying {
                setMotion(.spinning)
            }
        }
        .onChange(of: isPlaying) { _, newValue in
            guard !isScrubbing else { return }
            setMotion(newValue ? .spinning : .decelerating)
        }
        .onChange(of: isScrubbing) { _, scrubbing in
            if scrubbing {
                scrubStartTime = currentTime
                setMotion(.stopped)
            } else {
                baseAngle += scrubOffset
                scrubOffset = 0
                setMotion(isPlaying ? .spinning : .stopped)
            }
        }
        .onChange(of: currentTime) { _, newValue in
            guard isScrubbing else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                scrubOffset = (newValue - scrubStartTime) * scrubDegreesPerSecond
            }
        }
        .task(id: motion) {
            guard motion == .decelerating else { return }
            try? await Task.sleep(for: .seconds(decelerationDuration))
            guard !Task.isCancelled, motion == .decelerating else { return }
            setMotion(.stopped)
        }
    }

    private func angle(at date: Date) -> Double {
        let elapsed = max(0, date.timeIntervalSince(anchorDate))
        switch motion {
        case .spinning:
            return baseAngle + spinSpeed * elapsed
        case .decelerating:
            return baseAngle + spinSpeed / decayRate * (1 - exp(-decayRate * elapsed))
        case .stopped:
            return baseAngle
        }
    }

    private func setMotion(_ newMotion: Motion) {
        let now = Date.now
        baseAngle = angle(at: now)
        anchorDate = now
        motion = newMotion
    }
}

private struct VinylDisc: View, Equatable {
    let song: Song

    static func == (lhs: VinylDisc, rhs: VinylDisc) -> Bool {
        lhs.song.Id == rhs.song.Id && lhs.song.coverImageData?.count == rhs.song.coverImageData?.count
    }

    var body: some View {
        LargeSongCover(song)
            .clipShape(Circle())
    }
}

//#Preview {
//    @Previewable @State var currentTime: Double = 0
//    @Previewable @State var isScrubbing: Bool = false
//    SpinningVinyl(song: Song(Id: "Id", Name: "Name", IndexNumber: 1, Album: "Album", AlbumId: "Id", RunTimeTicks: 120000, Artists: ["Artist"], Genres: ["Metal"], UserData: SongUserData(IsFavorite: false, PlayCount: 1), DateCreated: ""), isPlaying: false, currentTime: $currentTime, isScrubbing: $isScrubbing)
//}
