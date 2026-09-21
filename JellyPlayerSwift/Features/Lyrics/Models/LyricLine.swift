//
//  LyricLine.swift
//  JellyPlayerSwift
//
//  Created by Nikola on 21. 9. 2026..
//

import Foundation

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

struct LyricsResult: Equatable {
    var lines: [LyricLine]
    var isSynced: Bool
}

struct LRCLibResponse: Decodable {
    let syncedLyrics: String?
    let plainLyrics: String?
}
