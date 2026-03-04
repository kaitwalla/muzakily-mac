import Foundation
import SwiftUI

@MainActor
final class AuthManager: ObservableObject {
    static let shared = AuthManager()

    @Published var isAuthenticated = false
    @Published var currentUser: User?
    @Published var isLoading = false
    @Published var error: String?

    private init() {
        // Check for existing token on init
        if let token = KeychainHelper.shared.getToken(), !token.isEmpty {
            isAuthenticated = true
            currentUser = KeychainHelper.shared.getUser()
        }
    }

    // MARK: - Login

    func login(email: String, password: String, serverURL: String) async {
        isLoading = true
        error = nil

        let normalizedURL = normalizeURL(serverURL)

        // Temporarily set URL for the API request
        do {
            try KeychainHelper.shared.saveBaseURL(normalizedURL)
        } catch {
            self.error = "Failed to save server URL"
            isLoading = false
            return
        }

        let request = LoginRequest(
            email: email,
            password: password,
            deviceName: "Muzakily macOS"
        )

        do {
            let response: LoginResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.login,
                method: .post,
                body: request,
                requiresAuth: false
            )

            try KeychainHelper.shared.saveToken(response.token)
            try KeychainHelper.shared.saveUser(response.user)

            currentUser = response.user
            isAuthenticated = true
            error = nil

            // Fetch app config (Pusher credentials, etc.)
            await fetchAppConfig()
        } catch let networkError as NetworkError {
            // Clear invalid URL on failure
            KeychainHelper.shared.clearAll()
            error = networkError.localizedDescription
        } catch {
            // Clear invalid URL on failure
            KeychainHelper.shared.clearAll()
            self.error = error.localizedDescription
        }

        isLoading = false
    }

    // MARK: - Logout

    func logout() async {
        isLoading = true

        // Try to logout on server (ignore errors)
        do {
            try await APIClient.shared.requestVoid(
                endpoint: APIConfig.Endpoints.logout,
                method: .delete
            )
        } catch {
            // Ignore logout errors - we'll clear local state anyway
        }

        // Clear all local data
        KeychainHelper.shared.clearAll()
        LibraryStore.shared.clearAll()

        currentUser = nil
        isAuthenticated = false
        isLoading = false
    }

    // MARK: - Handle Unauthorized

    func handleUnauthorized() {
        KeychainHelper.shared.clearAll()
        currentUser = nil
        isAuthenticated = false
        error = "Session expired. Please log in again."
    }

    // MARK: - Refresh User

    func refreshUser() async {
        guard isAuthenticated else { return }

        do {
            let response: UserResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.user
            )
            currentUser = response.data
            try KeychainHelper.shared.saveUser(response.data)
        } catch {
            // Ignore refresh errors
        }
    }

    // MARK: - App Config

    func fetchAppConfig() async {
        do {
            let response: AppConfigResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.config
            )

            if let key = response.pusherKey, let cluster = response.pusherCluster {
                try KeychainHelper.shared.savePusherConfig(key: key, cluster: cluster)
            }
        } catch {
            // Config endpoint may not exist - not critical
            print("[Auth] Failed to fetch app config: \(error.localizedDescription)")
        }
    }

    // MARK: - Helpers

    private func normalizeURL(_ url: String) -> String {
        var normalized = url.trimmingCharacters(in: .whitespacesAndNewlines)

        // Remove trailing slash
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }

        // Ensure it ends with /api/v1
        if !normalized.hasSuffix("/api/v1") {
            if normalized.hasSuffix("/api") {
                normalized += "/v1"
            } else {
                normalized += "/api/v1"
            }
        }

        return normalized
    }
}
