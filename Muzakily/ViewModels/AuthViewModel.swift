import Foundation
import SwiftUI

@MainActor
class AuthViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var serverURL = ""
    @Published var isLoading = false
    @Published var error: String?
    @Published var showPassword = false

    private let authManager: AuthManager

    init(authManager: AuthManager? = nil) {
        self.authManager = authManager ?? AuthManager.shared

        // Load saved server URL
        if let savedURL = KeychainHelper.shared.getBaseURL() {
            // Strip /api/v1 for display
            serverURL = savedURL
                .replacingOccurrences(of: "/api/v1", with: "")
                .replacingOccurrences(of: "/api", with: "")
        }
    }

    var isValid: Bool {
        !email.isEmpty && !password.isEmpty && !serverURL.isEmpty
    }

    func login() async {
        guard isValid else {
            error = "Please fill in all fields"
            return
        }

        isLoading = true
        error = nil

        await authManager.login(email: email, password: password, serverURL: serverURL)

        if let authError = authManager.error {
            error = authError
        }

        isLoading = false
    }

    func clearError() {
        error = nil
        authManager.error = nil
    }
}
