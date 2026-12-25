//
//  SpinningVinyl.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/18/25.
//

import SwiftUI

@Observable
final class VinylRotation {
    enum Motion {
        case spinning, decelerating, stopped
    }

    private(set) var motion: Motion = .stopped
    var scrubOffset: Double = 0

    private var baseAngle: Double = 0
    private var anchorDate: Date = .now
    private var scrubStartOffset: Double = 0
    private var scrubStartTime: Double = 0

    private let spinSpeed: Double = 20
    private let decayRate: Double = 2
    private let scrubDegreesPerSecond: Double = 3

    func angle(at date: Date) -> Double {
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

    func setMotion(_ newMotion: Motion) {
        let now = Date.now
        baseAngle = angle(at: now)
        anchorDate = now
        motion = newMotion
    }

    func beginScrub(at time: Double) {
        scrubStartTime = time
        scrubStartOffset = scrubOffset
        setMotion(.stopped)
    }

    func scrubTarget(for time: Double) -> Double {
        scrubStartOffset + (time - scrubStartTime) * scrubDegreesPerSecond
    }
}

struct SpinningVinyl: View {
    let song: Song
    let isPlaying: Bool
    let rotation: VinylRotation
    @Binding var currentTime: Double
    @Binding var isScrubbing: Bool

    private let decelerationDuration: Double = 2.5
    private let scrubAnimation: Animation = .interactiveSpring(response: 0.22, dampingFraction: 0.9)

    var body: some View {
        TimelineView(.animation(paused: rotation.motion == .stopped)) { context in
            VinylDisc(song: song)
                .equatable()
                .rotationEffect(.degrees(rotation.angle(at: context.date) + rotation.scrubOffset))
        }
        .onAppear {
            if isPlaying && !isScrubbing && rotation.motion != .spinning {
                rotation.setMotion(.spinning)
            }
        }
        .onChange(of: isPlaying) { _, newValue in
            guard !isScrubbing else { return }
            rotation.setMotion(newValue ? .spinning : .decelerating)
        }
        .onChange(of: isScrubbing) { _, scrubbing in
            if scrubbing {
                rotation.beginScrub(at: currentTime)
            } else {
                rotation.setMotion(isPlaying ? .spinning : .stopped)
            }
        }
        .onChange(of: currentTime) { _, newValue in
            guard isScrubbing else { return }
            withAnimation(scrubAnimation) {
                rotation.scrubOffset = rotation.scrubTarget(for: newValue)
            }
        }
        .task(id: rotation.motion) {
            guard rotation.motion == .decelerating else { return }
            try? await Task.sleep(for: .seconds(decelerationDuration))
            guard !Task.isCancelled, rotation.motion == .decelerating else { return }
            rotation.setMotion(.stopped)
        }
    }
}

private struct VinylDisc: View, Equatable {
    let song: Song
    private let hasLocalCover: Bool

    init(song: Song) {
        self.song = song
        self.hasLocalCover = song.coverImage != nil
    }

    static func == (lhs: VinylDisc, rhs: VinylDisc) -> Bool {
        lhs.song.Id == rhs.song.Id && lhs.hasLocalCover == rhs.hasLocalCover
    }

    var body: some View {
        LargeSongCover(song)
            .clipShape(Circle())
    }
}
