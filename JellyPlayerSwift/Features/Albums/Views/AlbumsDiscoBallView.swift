//
//  AlbumsDiscoBallView.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 26. 7. 2026..
//

import SwiftUI

struct SpherePoint: Identifiable {
    let id: String
    let album: Album
    let baseX: Double
    let baseY: Double
    let baseZ: Double
}

private struct DiscoBallRotation {
    static let decay = 2.5

    var yaw: Double = 0
    var pitch: Double = 0
    var velocityYaw: Double = 0
    var velocityPitch: Double = 0
    var releasedAt: Date = .now
    var isDragging = false

    func angles(at date: Date, autoSpeed: Double) -> (yaw: Double, pitch: Double) {
        guard !isDragging else { return (yaw, pitch) }
        let elapsed = max(0, date.timeIntervalSince(releasedAt))
        let glide = (1 - exp(-Self.decay * elapsed)) / Self.decay
        return (
            yaw + velocityYaw * glide + autoSpeed * elapsed,
            pitch + velocityPitch * glide
        )
    }
}

struct AlbumsDiscoBallView: View {
    @Namespace private var albumViewAnimation
    @State private var viewModel = ViewModel()
    @State private var rotation = DiscoBallRotation()
    @State private var dragStart: (yaw: Double, pitch: Double)?
    @State private var isVisible = false

    var rotationSpeed: Double = 4

    private let dragSensitivity = 0.4

    init(rotationSpeed: Double = 4) {
        self.rotationSpeed = rotationSpeed
    }

    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView("Loading albums…")
            } else {
                GeometryReader { geo in
                    let size = min(geo.size.width, geo.size.height)
                    let radius = size * 0.42
                    let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                    
                    let countFactor = max(1.0, sqrt(Double(viewModel.points.count) / 30.0))
                    let baseItemSize = (size * 0.18) / countFactor

                    TimelineView(.animation(paused: !isVisible)) { timeline in
                        let angles = rotation.angles(at: timeline.date, autoSpeed: rotationSpeed)
                        let angleY = Angle(degrees: angles.yaw).radians
                        let angleX = Angle(degrees: angles.pitch).radians

                        let projected = viewModel.points.map { pt -> (SpherePoint, CGPoint, CGFloat, CGFloat) in
                            let cosY = cos(angleY), sinY = sin(angleY)
                            let x1 = pt.baseX * cosY - pt.baseZ * sinY
                            let z1 = pt.baseX * sinY + pt.baseZ * cosY
                            let y1 = pt.baseY

                            let cosX = cos(angleX), sinX = sin(angleX)
                            let y2 = y1 * cosX - z1 * sinX
                            let z2 = y1 * sinX + z1 * cosX

                            let screen = CGPoint(
                                x: center.x + CGFloat(x1) * radius,
                                y: center.y + CGFloat(y2) * radius
                            )
                            let depth = (z2 + 1) / 2
                            let scale = 0.45 + depth * 0.7
                            let opacity = 0.35 + depth * 0.65
                            return (pt, screen, CGFloat(scale), CGFloat(opacity))
                        }
                        .sorted { $0.2 < $1.2 }

                        ZStack {
                            ForEach(projected, id: \.0.id) { pt, screen, scale, opacity in
                                NavigationLink {
                                    AlbumTracksView(album: pt.album)
                                        .navigationTransition(.zoom(sourceID: pt.album.Id, in: albumViewAnimation))
                                } label: {
                                    Cover(url: pt.album.coverUrl)
                                        .clipShape(.circle)
                                        .scaleEffect(0.9)
                                }
                                .buttonStyle(.plain)
                                .frame(width: baseItemSize, height: baseItemSize)
                                .scaleEffect(scale)
                                .opacity(opacity)
                                .position(screen)
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("Album: \(pt.album.Name) by \(pt.album.getArtist)")
                                .contextMenu {
                                    ContextButton(isDestructive: false, text: "Instant mix", systemImage: "safari") {
                                        AlbumService().generateAndPlayInstantMix(albumId: pt.album.Id)
                                    }
                                    ContextButton(isDestructive: false, text: "Download album", systemImage: "arrow.down.circle") {
                                        AlbumService().downloadAlbum(albumId: pt.album.Id)
                                    }
                                }
                            }
                        }
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .contentShape(.circle)
                .highPriorityGesture(spinGesture)
                .padding()
            }
        }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }

    private var spinGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if dragStart == nil {
                    let current = rotation.angles(at: .now, autoSpeed: rotationSpeed)
                    dragStart = current
                    rotation.isDragging = true
                }
                guard let dragStart else { return }
                rotation.yaw = dragStart.yaw - value.translation.width * dragSensitivity * yawDirection(for: dragStart.pitch)
                rotation.pitch = dragStart.pitch - value.translation.height * dragSensitivity
            }
            .onEnded { value in
                rotation.velocityYaw = -value.velocity.width * dragSensitivity * yawDirection(for: dragStart?.pitch ?? rotation.pitch)
                rotation.velocityPitch = -value.velocity.height * dragSensitivity
                rotation.releasedAt = .now
                rotation.isDragging = false
                dragStart = nil
            }
    }

    private func yawDirection(for pitch: Double) -> Double {
        cos(Angle(degrees: pitch).radians) >= 0 ? 1 : -1
    }
}

#Preview {
    NavigationStack {
        AlbumsDiscoBallView()
    }
}
