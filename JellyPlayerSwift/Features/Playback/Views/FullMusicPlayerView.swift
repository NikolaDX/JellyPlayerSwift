//
//  FullMusicPlayerView.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/18/25.
//

import SwiftUI

struct FullMusicPlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var viewModel = ViewModel()
    @State private var lastHapticTime: Double = 0
    @State private var discDragOffset: CGFloat = 0

    @Namespace private var artworkNamespace

    private var foreground: Color {
        viewModel.coverDominantColor.readableForeground
    }

    var body: some View {
        VStack(spacing: 0) {
            grabber

            if viewModel.panel == .player {
                playerPanel
            } else {
                compactHeader
                    .padding(.top, 8)

                panelContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            controls
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .foregroundStyle(foreground)
        .gesture(VerticalFlickGesture(isEnabled: viewModel.panel == .player) { dismiss() })
        .background {
            GradientView(color: viewModel.coverDominantColor)
        }
        .onChange(of: viewModel.currentSong) {
            withAnimation {
                viewModel.updateDominantColor()
            }
        }
        .onChange(of: viewModel.sliderTime) {
            if viewModel.isEditing {
                triggerScrubHaptic()
            }
        }
        .onChange(of: scenePhase) {
            if scenePhase != .active {
                discDragOffset = 0
            }
        }
        .onChange(of: viewModel.panel) {
            discDragOffset = 0
        }
    }

    // MARK: - Header

    private var grabber: some View {
        Button {
            dismiss()
        } label: {
            Capsule()
                .fill(foreground.opacity(0.4))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close player")
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            if let song = viewModel.currentSong {
                vinyl(for: song)
                    .frame(width: 64, height: 64)
                    .matchedGeometryEffect(id: "artwork", in: artworkNamespace)
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.title)
                    .font(.headline)
                    .lineLimit(1)

                Text(viewModel.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            favoriteButton
        }
    }

    // MARK: - Panels

    private var playerPanel: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)

            if let song = viewModel.currentSong {
                vinyl(for: song)
                    .aspectRatio(1, contentMode: .fit)
                    .matchedGeometryEffect(id: "artwork", in: artworkNamespace)
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                    .padding(.horizontal, 8)
                    .offset(x: discDragOffset)
                    .contentShape(Circle())
                    .gesture(songSwipeGesture)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 16)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.title)
                        .font(.title3.bold())
                        .lineLimit(1)

                    Text(viewModel.artist)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text(viewModel.album)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                favoriteButton
            }
            .padding(.bottom, 16)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var panelContent: some View {
        switch viewModel.panel {
        case .player:
            EmptyView()
        case .lyrics:
            LyricsView(accentColor: foreground)
                .transition(.opacity)
        case .queue:
            QueueView(accentColor: foreground)
                .transition(.opacity)
        }
    }

    private func vinyl(for song: Song) -> some View {
        SpinningVinyl(
            song: song,
            isPlaying: viewModel.isPlaying,
            currentTime: $viewModel.sliderTime,
            isScrubbing: $viewModel.isEditing
        )
    }

    private var favoriteButton: some View {
        FavoriteButton(isFavorite: viewModel.isFavorite) {
            viewModel.toggleFavorite()
        }
        .font(.title3)
        .frame(width: 40, height: 40)
        .background(foreground.opacity(0.15), in: Circle())
        .accessibilityLabel("Toggle favorite")
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 16) {
            progressBar
            transportControls
            bottomBar
        }
        .padding(.top, 8)
    }

    private var progressBar: some View {
        VStack(spacing: 4) {
            Slider(value: $viewModel.sliderTime, in: 0...max(viewModel.duration, 1), onEditingChanged: { editing in
                if !editing {
                    viewModel.seek(to: viewModel.sliderTime)
                    viewModel.isEditing = false
                } else {
                    viewModel.isEditing = true
                }
            })
            .onChange(of: viewModel.currentTime) {
                if !viewModel.isEditing {
                    viewModel.sliderTime = viewModel.currentTime
                }
            }
            .tint(foreground)
            .accessibilityLabel("Playback position")
            .accessibilityValue(viewModel.formattedCurrentTime)
            .accessibilityHint("Swipe up or down with one finger to adjust playback position")
            .accessibilityAdjustableAction { direction in
                let step = 5.0
                switch direction {
                case .increment:
                    let newTime = min(viewModel.sliderTime + step, viewModel.duration)
                    viewModel.seek(to: newTime)
                    viewModel.sliderTime = newTime
                case .decrement:
                    let newTime = max(viewModel.sliderTime - step, 0)
                    viewModel.seek(to: newTime)
                    viewModel.sliderTime = newTime
                default:
                    break
                }
            }

            HStack {
                Text(viewModel.formattedCurrentTime)
                    .accessibilityLabel("Current progress: \(viewModel.formattedCurrentTime)")

                Spacer()

                Text(viewModel.formattedDuration)
                    .accessibilityLabel("Song duration: \(viewModel.formattedDuration)")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var transportControls: some View {
        HStack {
            IconButton(icon: Image(systemName: "backward.fill")) {
                viewModel.previousSong()
            }
            .font(.system(size: 32))
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Previous song")

            ConditionalIconButton(
                condition: viewModel.isPlaying,
                trueLabel: Image(systemName: "pause.fill"),
                falseLabel: Image(systemName: "play.fill")) {
                    viewModel.togglePlayPause()
                }
                .font(.system(size: 46))
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Toggle play-pause")

            IconButton(icon: Image(systemName: "forward.fill")) {
                viewModel.nextSong()
            }
            .font(.system(size: 32))
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Next song")
        }
        .buttonStyle(.plain)
        .frame(height: 64)
    }

    private var bottomBar: some View {
        HStack {
            ShuffleQueueButton()
                .frame(maxWidth: .infinity)

            panelButton(.lyrics, icon: "quote.bubble", activeIcon: "quote.bubble.fill", label: "Lyrics") {
                viewModel.toggleLyrics()
            }

            panelButton(.queue, icon: "list.bullet", activeIcon: "list.bullet", label: "Queue") {
                viewModel.toggleQueue()
            }

            RepeatModeButton()
                .frame(maxWidth: .infinity)
        }
        .font(.title2)
        .buttonStyle(.plain)
    }

    private func panelButton(_ panel: PanelMode, icon: String, activeIcon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        let isActive = viewModel.panel == panel

        return Button(action: action) {
            Image(systemName: isActive ? activeIcon : icon)
                .frame(width: 44, height: 36)
                .background(foreground.opacity(isActive ? 0.2 : 0), in: .rect(cornerRadius: 10))
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Gestures

    private var songSwipeGesture: HorizontalPanGesture {
        HorizontalPanGesture { translation in
            discDragOffset = translation
        } onEnded: { translation in
            if translation > 50 {
                withAnimation(.easeInOut) { viewModel.previousSong() }
            } else if translation < -50 {
                withAnimation(.easeInOut) { viewModel.nextSong() }
            }
            withAnimation(.easeInOut) { discDragOffset = 0 }
        }
    }

    private func triggerScrubHaptic() {
        let interval = 2.0
        guard abs(viewModel.sliderTime - lastHapticTime) >= interval else { return }
        lastHapticTime = viewModel.sliderTime
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
}

private struct HorizontalPanGesture: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .began, .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation)
        case .cancelled, .failed:
            onEnded(0)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

private struct VerticalFlickGesture: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onFlick: () -> Void

    private let minimumVelocity: CGFloat = 800

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = false
        recognizer.isEnabled = isEnabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .ended else { return }
        let velocity = recognizer.velocity(in: recognizer.view)
        if velocity.y > minimumVelocity && velocity.y > abs(velocity.x) {
            onFlick()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return velocity.y > 0 && velocity.y > abs(velocity.x)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
