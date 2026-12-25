//
//  JellyfinClientInfo.swift
//  JellyPlayerSwift
//

import UIKit

@MainActor
enum JellyfinClientInfo {
    nonisolated static let client = "JellyPlayerApp"
    nonisolated static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "UnknownVersion"
    static let deviceName = UIDevice.current.name
    static let deviceId = UIDevice.current.identifierForVendor?.uuidString ?? "Unknown"

    static func authorizationHeader(token: String?) -> String {
        var fields = [
            ("Client", client),
            ("Device", deviceName),
            ("DeviceId", deviceId),
            ("Version", version)
        ]
        if let token {
            fields.append(("Token", token))
        }
        let pairs = fields.map { key, value in
            "\(key)=\"\(value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value)\""
        }
        return "MediaBrowser " + pairs.joined(separator: ", ")
    }
}
