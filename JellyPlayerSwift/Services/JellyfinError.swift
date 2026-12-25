//
//  JellyfinError.swift
//  JellyPlayerSwift
//

import Foundation

enum JellyfinError: LocalizedError {
    case notSignedIn
    case invalidURL
    case badStatus(Int)
    case invalidResponse
    case musicLibraryNotFound

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return String(localized: "You're not signed in to a Jellyfin server.")
        case .invalidURL:
            return String(localized: "The server address is invalid.")
        case .badStatus(let code):
            return String(localized: "The server responded with an error (\(code)).")
        case .invalidResponse:
            return String(localized: "The server sent a response that couldn't be read.")
        case .musicLibraryNotFound:
            return String(localized: "No music library was found on the server.")
        }
    }
}
