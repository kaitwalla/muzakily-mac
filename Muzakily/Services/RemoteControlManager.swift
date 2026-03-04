import Foundation
import Combine
import PusherSwift

@MainActor
final class RemoteControlManager: ObservableObject {
    static let shared = RemoteControlManager()

    @Published var isConnected = false
    @Published var remotes: [Remote] = []
    @Published var currentRemoteId: String?
    @Published var activePlaybackRemote: Remote?
    @Published var error: String?

    private var pusher: Pusher?
    private var channel: PusherChannel?
    private var isRegistered = false

    private init() {}

    // MARK: - Remote Registration

    func register() async {
        guard AuthManager.shared.isAuthenticated else { return }

        do {
            let deviceName = Host.current().localizedName ?? "Mac"
            let deviceId = getOrCreateDeviceId()
            let request = RegisterRemoteRequest(
                deviceId: deviceId,
                name: deviceName,
                type: .macos,
                pushToken: nil
            )

            let response: SingleRemoteResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.devices,
                method: .post,
                body: request
            )

            currentRemoteId = response.data.id
            isRegistered = true

            // Load other remotes
            await loadRemotes()

            // Connect to Pusher for real-time updates
            connectPusher()

        } catch {
            self.error = "Failed to register remote: \(error.localizedDescription)"
        }
    }

    private func getOrCreateDeviceId() -> String {
        let key = "MuzakilyDeviceId"
        if let existingId = UserDefaults.standard.string(forKey: key) {
            return existingId
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: key)
        return newId
    }

    func unregister() async {
        guard let remoteId = currentRemoteId else { return }

        do {
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.device(remoteId),
                method: .delete
            )
        } catch {
            // Ignore errors on unregister
        }

        disconnectPusher()
        currentRemoteId = nil
        isRegistered = false
        remotes = []
    }

    // MARK: - Remote List

    func loadRemotes() async {
        do {
            let response: RemoteResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.devices
            )
            remotes = response.data
        } catch {
            self.error = "Failed to load remotes: \(error.localizedDescription)"
        }
    }

    // MARK: - Pusher Connection

    private func connectPusher() {
        guard let user = AuthManager.shared.currentUser,
              let token = KeychainHelper.shared.getToken(),
              let baseURL = KeychainHelper.shared.getBaseURL() else {
            print("[RemoteControl] Missing auth for Pusher connection")
            return
        }

        let pusherKey = APIConfig.pusherKey
        guard !pusherKey.isEmpty else {
            print("[RemoteControl] Pusher key not configured")
            return
        }

        // Build auth endpoint URL (remove /api/v1 for broadcasting)
        let authURL = baseURL
            .replacingOccurrences(of: "/api/v1", with: "")
            .replacingOccurrences(of: "/api", with: "")
            + "/broadcasting/auth"

        let options = PusherClientOptions(
            authMethod: AuthMethod.authRequestBuilder(authRequestBuilder: PusherAuthRequestBuilder(
                authURL: authURL,
                token: token
            )),
            host: .cluster(APIConfig.pusherCluster)
        )

        pusher = Pusher(key: pusherKey, options: options)
        pusher?.delegate = self

        // Subscribe to private player channel
        let channelName = "private-player.\(user.id)"
        channel = pusher?.subscribe(channelName)

        // Bind to events
        channel?.bind(eventName: "player.command", eventCallback: { [weak self] event in
            self?.handleCommandEvent(event)
        })

        channel?.bind(eventName: "player.state", eventCallback: { [weak self] event in
            self?.handleStateEvent(event)
        })

        channel?.bind(eventName: "queue.sync", eventCallback: { [weak self] event in
            self?.handleQueueSyncEvent(event)
        })

        pusher?.connect()
        print("[RemoteControl] Connecting to Pusher channel: \(channelName)")
    }

    private func disconnectPusher() {
        pusher?.disconnect()
        pusher = nil
        channel = nil
        isConnected = false
    }

    // MARK: - Event Handlers

    private func handleCommandEvent(_ event: PusherEvent) {
        guard let data = event.data,
              let jsonData = data.data(using: .utf8) else { return }

        do {
            let command = try JSONDecoder().decode(PlayerCommandPayload.self, from: jsonData)

            // Only handle commands for this device
            guard command.targetDeviceId == currentRemoteId else { return }

            print("[RemoteControl] Received command: \(command.command)")

            switch command.command {
            case "play":
                PlayerManager.shared.resume()
            case "pause":
                PlayerManager.shared.pause()
            case "next":
                PlayerManager.shared.playNext()
            case "prev", "previous":
                PlayerManager.shared.playPrevious()
            case "seek":
                if let position = command.payload?["position"] as? Double {
                    PlayerManager.shared.seek(to: position)
                }
            case "volume":
                if let volume = command.payload?["volume"] as? Double {
                    PlayerManager.shared.setVolume(Float(volume))
                }
            case "stop":
                PlayerManager.shared.stop()
            default:
                print("[RemoteControl] Unknown command: \(command.command)")
            }
        } catch {
            print("[RemoteControl] Failed to decode command: \(error)")
        }
    }

    private func handleStateEvent(_ event: PusherEvent) {
        // Handle state updates from other devices
        // This can be used to show what's playing on other devices
        print("[RemoteControl] Received state update")
    }

    private func handleQueueSyncEvent(_ event: PusherEvent) {
        // Handle queue sync from other devices
        print("[RemoteControl] Received queue sync")
    }

    // MARK: - Send Commands

    func sendCommand(to remote: Remote, command: RemoteCommand.CommandType, payload: [String: Any]? = nil) async {
        do {
            var codablePayload: [String: AnyCodableValue]? = nil
            if let payload = payload {
                codablePayload = payload.mapValues { AnyCodableValue($0) }
            }

            let request = SendRemoteCommandRequest(
                targetDeviceId: remote.id,
                command: command.rawValue,
                payload: codablePayload
            )

            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.deviceCommands,
                method: .post,
                body: request
            )
        } catch {
            self.error = "Failed to send command: \(error.localizedDescription)"
        }
    }

    func playOnRemote(_ remote: Remote) async {
        activePlaybackRemote = remote
        await sendCommand(to: remote, command: .play)
    }

    func pauseOnRemote(_ remote: Remote) async {
        await sendCommand(to: remote, command: .pause)
    }

    func nextOnRemote(_ remote: Remote) async {
        await sendCommand(to: remote, command: .next)
    }

    func previousOnRemote(_ remote: Remote) async {
        await sendCommand(to: remote, command: .previous)
    }

    func setVolumeOnRemote(_ remote: Remote, volume: Float) async {
        await sendCommand(to: remote, command: .volume, payload: ["volume": volume])
    }

    func seekOnRemote(_ remote: Remote, position: Double) async {
        await sendCommand(to: remote, command: .seek, payload: ["position": position])
    }

    // MARK: - Heartbeat

    func sendHeartbeat() async {
        guard let deviceId = currentRemoteId else { return }

        do {
            let request = HeartbeatRequest(
                deviceId: deviceId,
                isPlaying: PlayerManager.shared.isPlaying,
                currentSongId: PlayerManager.shared.currentSong?.id,
                position: PlayerManager.shared.currentTime,
                volume: PlayerManager.shared.volume
            )

            try await APIClient.shared.requestVoid(
                endpoint: "/player/heartbeat",
                method: .post,
                body: request
            )
        } catch {
            // Silently ignore heartbeat failures
        }
    }
}

// MARK: - Pusher Delegate

extension RemoteControlManager: PusherDelegate {
    nonisolated func changedConnectionState(from old: ConnectionState, to new: ConnectionState) {
        Task { @MainActor in
            isConnected = (new == .connected)
            print("[RemoteControl] Pusher connection state: \(old) -> \(new)")
        }
    }

    nonisolated func subscribedToChannel(name: String) {
        print("[RemoteControl] Subscribed to channel: \(name)")
    }

    nonisolated func failedToSubscribeToChannel(name: String, response: URLResponse?, data: String?, error: NSError?) {
        print("[RemoteControl] Failed to subscribe to \(name): \(error?.localizedDescription ?? "unknown")")
    }

    nonisolated func receivedError(error: PusherError) {
        print("[RemoteControl] Pusher error: \(error.message)")
    }

    nonisolated func debugLog(message: String) {
        // Uncomment for debugging
        // print("[Pusher] \(message)")
    }
}

// MARK: - Pusher Auth Request Builder

class PusherAuthRequestBuilder: AuthRequestBuilderProtocol {
    private let authURL: String
    private let token: String

    init(authURL: String, token: String) {
        self.authURL = authURL
        self.token = token
    }

    func requestFor(socketID: String, channelName: String) -> URLRequest? {
        guard let url = URL(string: authURL) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let body = "socket_id=\(socketID)&channel_name=\(channelName)"
        request.httpBody = body.data(using: .utf8)

        return request
    }
}

// MARK: - Supporting Types

struct PlayerCommandPayload: Codable {
    let targetDeviceId: String
    let command: String
    let payload: [String: Any]?

    enum CodingKeys: String, CodingKey {
        case targetDeviceId = "target_device_id"
        case command
        case payload
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        targetDeviceId = try container.decode(String.self, forKey: .targetDeviceId)
        command = try container.decode(String.self, forKey: .command)

        // Decode payload as generic dictionary
        if let payloadData = try? container.decode([String: AnyCodableValue].self, forKey: .payload) {
            payload = payloadData.mapValues { $0.value }
        } else {
            payload = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(targetDeviceId, forKey: .targetDeviceId)
        try container.encode(command, forKey: .command)
        // Encoding payload not needed for receiving
    }
}

struct HeartbeatRequest: Codable {
    let deviceId: String
    let isPlaying: Bool
    let currentSongId: String?
    let position: Double
    let volume: Float

    enum CodingKeys: String, CodingKey {
        case deviceId = "device_id"
        case isPlaying = "is_playing"
        case currentSongId = "current_song_id"
        case position
        case volume
    }
}
