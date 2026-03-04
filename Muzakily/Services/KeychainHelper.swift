import Foundation
import Security

final class KeychainHelper {
    static let shared = KeychainHelper()

    private let service = "com.muzakily.macos"

    private init() {}

    // MARK: - Token Storage

    func saveToken(_ token: String) throws {
        let data = Data(token.utf8)
        try save(data, forKey: "auth_token")
    }

    func getToken() -> String? {
        guard let data = get(forKey: "auth_token") else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func deleteToken() {
        delete(forKey: "auth_token")
    }

    // MARK: - User Storage

    func saveUser(_ user: User) throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(user)
        try save(data, forKey: "user")
    }

    func getUser() -> User? {
        guard let data = get(forKey: "user") else { return nil }
        let decoder = JSONDecoder()
        return try? decoder.decode(User.self, from: data)
    }

    func deleteUser() {
        delete(forKey: "user")
    }

    // MARK: - Base URL Storage

    func saveBaseURL(_ url: String) throws {
        let data = Data(url.utf8)
        try save(data, forKey: "base_url")
    }

    func getBaseURL() -> String? {
        guard let data = get(forKey: "base_url") else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Sync State Storage

    func saveSyncState(_ state: SyncState) throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(state)
        try save(data, forKey: "sync_state")
    }

    func getSyncState() -> SyncState? {
        guard let data = get(forKey: "sync_state") else { return nil }
        let decoder = JSONDecoder()
        return try? decoder.decode(SyncState.self, from: data)
    }

    func deleteSyncState() {
        delete(forKey: "sync_state")
    }

    // MARK: - Pusher Config Storage

    func savePusherConfig(key: String, cluster: String) throws {
        try save(Data(key.utf8), forKey: "pusher_key")
        do {
            try save(Data(cluster.utf8), forKey: "pusher_cluster")
        } catch {
            // Rollback the first write if second fails
            delete(forKey: "pusher_key")
            throw error
        }
    }

    func getPusherKey() -> String? {
        guard let data = get(forKey: "pusher_key") else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func getPusherCluster() -> String? {
        guard let data = get(forKey: "pusher_cluster") else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func deletePusherConfig() {
        delete(forKey: "pusher_key")
        delete(forKey: "pusher_cluster")
    }

    // MARK: - Generic Keychain Operations

    private func save(_ data: Data, forKey key: String) throws {
        // Delete existing item first
        delete(forKey: key)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unableToSave(status)
        }
    }

    private func get(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private func delete(forKey key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]

        SecItemDelete(query as CFDictionary)
    }

    // MARK: - Clear All

    func clearAll() {
        deleteToken()
        deleteUser()
        deleteSyncState()
        deletePusherConfig()
    }
}

enum KeychainError: LocalizedError {
    case unableToSave(OSStatus)
    case unableToRead(OSStatus)

    var errorDescription: String? {
        switch self {
        case .unableToSave(let status):
            return "Unable to save to keychain: \(status)"
        case .unableToRead(let status):
            return "Unable to read from keychain: \(status)"
        }
    }
}
