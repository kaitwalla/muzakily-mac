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
