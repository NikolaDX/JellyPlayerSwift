//
//  JellyfinService.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/15/25.
//

import Foundation
import JellyfinAPI
import UIKit

class JellyfinService {
    private var serverUrl: String? {
        get { return UserDefaults.standard.string(forKey: serverKey) }
        set { UserDefaults.standard.set(newValue, forKey: serverKey) }
    }
    
    private var userId: String? {
        get { return UserDefaults.standard.string(forKey: userKey) }
        set { UserDefaults.standard.set(newValue, forKey: userKey) }
    }
    
    private var accessToken: String? {
        get { return UserDefaults.standard.string(forKey: accessKey) }
        set { UserDefaults.standard.set(newValue, forKey: accessKey) }
    }
    
    private var musicLibraryId: String? {
        get { return UserDefaults.standard.string(forKey: libraryKey) }
        set { UserDefaults.standard.set(newValue, forKey: libraryKey) }
    }
    
    func fetchMusicLibraryId() async -> String? {
        if let cachedId = musicLibraryId {
            return cachedId
        }
        
        guard let server = serverUrl, let userId = userId, let token = accessToken else {
            return nil
        }
        
        guard let url = URL(string: "\(server)/Users/\(userId)/Views") else {
            return nil
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "GET"
        
        if let (data, response) = try? await URLSession.shared.data(for: request),
           let httpResponse = response as? HTTPURLResponse,
           httpResponse.statusCode == 200 {
            
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let items = json["Items"] as? [[String: Any]] {
                
                for item in items {
                    if let collectionType = item["CollectionType"] as? String,
                       collectionType == "music",
                       let id = item["Id"] as? String {
                        musicLibraryId = id
                        return id
                    }
                }
            }
        }
        
        return nil
    }
    
    func authenticateUser(server: String, username: String, password: String) async throws {
        guard let url = URL(string: "\(server)") else {
            throw URLError(.badURL)
        }
        
        let configuration = JellyfinClient.Configuration(
            url: url,
            client: JellyfinClientInfo.client,
            deviceName: await JellyfinClientInfo.deviceName,
            deviceID: await JellyfinClientInfo.deviceId,
            version: JellyfinClientInfo.version
        )
        
        let client = JellyfinClient(configuration: configuration)
        let response = try await client.signIn(username: username, password: password)
        userId = response.user?.id
        accessToken = response.accessToken
        serverUrl = server
        _ = await fetchMusicLibraryId()
    }
    
    func fetchItems(queryItems: [URLQueryItem]) async throws -> Data {
        guard let server = serverUrl, let userId = userId, let token = accessToken else {
            throw JellyfinError.notSignedIn
        }
        return try await get("\(server)/Users/\(userId)/Items", queryItems: queryItems, token: token)
    }
    
    func fetchSpecific(queryItems: [URLQueryItem], toFetch itemType: String) async throws -> Data {
        guard let server = serverUrl, let token = accessToken else {
            throw JellyfinError.notSignedIn
        }
        return try await get("\(server)/\(itemType)", queryItems: queryItems, token: token)
    }
    
    private func get(_ path: String, queryItems: [URLQueryItem], token: String) async throws -> Data {
        var components = URLComponents(string: path)
        components?.queryItems = queryItems
        
        guard let url = components?.url else {
            throw JellyfinError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "GET"
        request.timeoutInterval = serverRequestTimeout
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw JellyfinError.invalidResponse
        }
        guard httpResponse.statusCode == 200 else {
            throw JellyfinError.badStatus(httpResponse.statusCode)
        }
        return data
    }
    
    func addToServer(queryItems: [URLQueryItem], path: String) async throws {
        guard let server = serverUrl, let userId = userId, let token = accessToken else {
            return
        }
        
        var components = URLComponents(string: "\(server)/Users/\(userId)/\(path)")
        components?.queryItems = queryItems
        
        guard let url = components?.url else {
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func addToServerWithHttpBody(queryItems: [URLQueryItem], path: String, httpBody: [String: Any]) async throws {
        guard let server = serverUrl, let userId = userId, let token = accessToken else {
            return
        }
        
        var components = URLComponents(string: "\(server)/\(path)")
        
        var newQuery = queryItems
        newQuery.append(URLQueryItem(name: "userId", value: userId))
        
        components?.queryItems = newQuery
        
        guard let url = components?.url else {
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        request.httpBody = try JSONSerialization.data(withJSONObject: httpBody)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func removeFromServer(queryItems: [URLQueryItem], path: String) async throws {
        guard let server = serverUrl, let userId = userId, let token = accessToken else {
            return
        }
        
        var components = URLComponents(string: "\(server)/Users/\(userId)/\(path)")
        components?.queryItems = queryItems
        
        guard let url = components?.url else {
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "DELETE"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func removeFromServerWithHttpBody(queryItems: [URLQueryItem], path: String, httpBody: [String: Any]) async throws {
        guard let server = serverUrl, let token = accessToken else {
            return
        }
        
        var components = URLComponents(string: "\(server)/\(path)")
        components?.queryItems = queryItems
        
        guard let url = components?.url else {
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "DELETE"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        request.httpBody = try JSONSerialization.data(withJSONObject: httpBody)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func removeItemFromServer(queryItems: [URLQueryItem], path: String) async throws {
        guard let server = serverUrl, let token = accessToken else {
            return
        }
        
        var components = URLComponents(string: "\(server)/Items/\(path)")
        components?.queryItems = queryItems
        
        guard let url = components?.url else {
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue(await JellyfinClientInfo.authorizationHeader(token: token), forHTTPHeaderField: "Authorization")
        request.httpMethod = "DELETE"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func isValidJellyfinServer(_ serverURL: String, timeout: TimeInterval = 5) async -> Bool {
        guard let url = URL(string: serverURL + "/System/Info/Public") else {
            return false
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return false
            }

            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               json["ServerName"] != nil, json["Version"] != nil {
                return true
            } else {
                return false
            }
        } catch {
            return false
        }
    }
}
