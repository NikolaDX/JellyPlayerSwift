import Foundation

enum ServerStatus {
    case unknown
    case checking
    case reachable
    case unreachable
}

@MainActor
final class ServerStatusService: ObservableObject {
    static let shared = ServerStatusService()

    @Published private(set) var status: ServerStatus = .unknown

    private let jellyfinService = JellyfinService()

    private init() {}

    var isLibraryAvailable: Bool {
        NetworkService.shared.isConnected && status != .unreachable
    }

    func reconnect() async {
        if await checkServer() {
            await LibraryService.shared.loadAll(forceRefresh: true)
        }
    }

    @discardableResult
    func checkServer() async -> Bool {
        guard let server = UserDefaults.standard.string(forKey: serverKey) else {
            status = .unknown
            return false
        }

        status = .checking
        let reachable = await jellyfinService.isValidJellyfinServer(server, timeout: serverReachabilityTimeout)
        status = reachable ? .reachable : .unreachable
        return reachable
    }
}
