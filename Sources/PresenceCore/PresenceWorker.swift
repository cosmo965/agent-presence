import Foundation

public struct PresenceStatus: Equatable, Sendable {
    public enum Discord: Equatable, Sendable {
        case off, needsClientID, notRunning, connected
        case failed(String)
    }
    public enum T3: Equatable, Sendable {
        case closed, running
        case unreadable(String)
    }

    public var discord: Discord = .off
    public var t3: T3 = .closed
    /// What the card should show now. Shown as the preview even before Discord is set up.
    public var card: Card?

    public init() {}
}

/// One poll: read T3 Code, build the card, send it if it changed.
public actor PresenceWorker {
    /// Community clients report a limit of 5 updates per 20 seconds.
    private static let minimumSendInterval: TimeInterval = 5
    private static let maximumRetryDelay: TimeInterval = 60

    private let client: DiscordClient
    private var artKeys: Set<String> = []
    private var lastSent: Card?
    private var lastSentAt = Date.distantPast
    private var failure: PresenceStatus.Discord?
    private var retryAt = Date.distantPast
    private var retryDelay: TimeInterval = 5
    private var lastClientID = ""

    private let fetchArt: @Sendable (String) async -> Set<String>

    public init() {
        client = DiscordClient()
        fetchArt = Self.uploadedArt
    }

    init(socketDirectory: String, fetchArt: @escaping @Sendable (String) async -> Set<String>) {
        client = DiscordClient(socketDirectory: socketDirectory)
        self.fetchArt = fetchArt
    }

    public func tick(_ settings: PresenceSettings) async -> PresenceStatus {
        var status = PresenceStatus()
        guard settings.enabled else {
            disconnect()
            return status
        }

        let store = T3Store(home: settings.t3Home)
        if store.isRunning {
            do {
                let snapshot = try store.snapshot(hiding: settings.hiddenProjectIDs)
                status.t3 = .running
                status.card = CardBuilder.card(for: snapshot, settings: settings, artKeys: artKeys)
            } catch T3Error.database(let message) {
                status.t3 = .unreadable(message)
            } catch {
                status.t3 = .unreadable(error.localizedDescription)
            }
        }
        status.discord = await sync(status.card, settings)
        return status
    }

    private func sync(_ card: Card?, _ settings: PresenceSettings) async -> PresenceStatus.Discord {
        if settings.clientID != lastClientID {
            lastClientID = settings.clientID
            disconnect()
            artKeys = []
            failure = nil
            retryAt = .distantPast
            retryDelay = 5
        }
        guard settings.hasValidClientID else { return .needsClientID }

        do {
            try client.checkConnection()
            if !client.isConnected {
                lastSent = nil
                if Date() < retryAt { return failure ?? .notRunning }
                try client.connect(clientID: settings.clientID)
                artKeys = await fetchArt(settings.clientID)
                // Settings can change during that request. The next tick sends the card.
                return .connected
            }
            if card != lastSent, Date().timeIntervalSince(lastSentAt) >= Self.minimumSendInterval {
                try client.setActivity(card)
                lastSent = card
                lastSentAt = Date()
            }
            failure = nil
            retryDelay = 5
            return .connected
        } catch DiscordError.rejected(let message) {
            failure = .failed(message)
        } catch {
            failure = .notRunning
        }
        disconnect()
        retryAt = Date().addingTimeInterval(retryDelay)
        retryDelay = min(retryDelay * 2, Self.maximumRetryDelay)
        return failure ?? .notRunning
    }

    private func disconnect() {
        client.disconnect()
        lastSent = nil
    }

    /// Names of images uploaded to the Discord application. Public information, no sign-in needed.
    @Sendable private static func uploadedArt(clientID: String) async -> Set<String> {
        struct Asset: Decodable { let name: String }
        guard let url = URL(string: "https://discord.com/api/v10/oauth2/applications/\(clientID)/assets") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let assets = try? JSONDecoder().decode([Asset].self, from: data) else { return [] }
        return Set(assets.map(\.name))
    }
}
