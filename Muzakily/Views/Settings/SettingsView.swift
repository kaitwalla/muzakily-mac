import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authManager: AuthManager

    @State private var serverURL: String = ""
    @State private var showSaveConfirmation = false
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.headline)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            Form {
                // Server Section
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Server URL")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        TextField("https://music.example.com", text: $serverURL)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()

                        Text("Enter the base URL of your Muzakily server (without /api/v1)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let error = error {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.caption)
                    }

                    HStack {
                        Spacer()

                        Button {
                            saveServerURL()
                        } label: {
                            if isSaving {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Text("Save & Reconnect")
                            }
                        }
                        .disabled(serverURL.isEmpty || isSaving)
                    }
                } header: {
                    Label("Server", systemImage: "server.rack")
                }

                // Account Section
                Section {
                    if let user = authManager.currentUser {
                        LabeledContent("Name", value: user.name)
                        LabeledContent("Email", value: user.email)
                    }

                    if let url = displayURL {
                        LabeledContent("Connected to", value: url)
                            .font(.caption)
                    }
                } header: {
                    Label("Account", systemImage: "person.circle")
                }

                // About Section
                Section {
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Build", value: buildNumber)
                } header: {
                    Label("About", systemImage: "info.circle")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 450, height: 400)
        .onAppear {
            loadCurrentURL()
        }
        .alert("Server Updated", isPresented: $showSaveConfirmation) {
            Button("OK") {
                dismiss()
            }
        } message: {
            Text("Server URL has been updated. You may need to sign in again if the server changed.")
        }
    }

    private var displayURL: String? {
        KeychainHelper.shared.getBaseURL()?
            .replacingOccurrences(of: "/api/v1", with: "")
            .replacingOccurrences(of: "/api", with: "")
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private func loadCurrentURL() {
        if let savedURL = KeychainHelper.shared.getBaseURL() {
            // Strip /api/v1 for display
            serverURL = savedURL
                .replacingOccurrences(of: "/api/v1", with: "")
                .replacingOccurrences(of: "/api", with: "")
        }
    }

    private func saveServerURL() {
        guard !serverURL.isEmpty else { return }

        isSaving = true
        error = nil

        // Normalize the URL
        var normalizedURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)

        // Remove trailing slashes
        while normalizedURL.hasSuffix("/") {
            normalizedURL.removeLast()
        }

        // Ensure https if no scheme
        if !normalizedURL.hasPrefix("http://") && !normalizedURL.hasPrefix("https://") {
            normalizedURL = "https://" + normalizedURL
        }

        // Append /api/v1 if not present
        if !normalizedURL.hasSuffix("/api/v1") {
            if normalizedURL.hasSuffix("/api") {
                normalizedURL += "/v1"
            } else {
                normalizedURL += "/api/v1"
            }
        }

        // Validate the URL
        guard URL(string: normalizedURL) != nil else {
            self.error = "Invalid URL format. Please enter a valid server address."
            isSaving = false
            return
        }

        do {
            try KeychainHelper.shared.saveBaseURL(normalizedURL)
            isSaving = false
            showSaveConfirmation = true
        } catch {
            self.error = "Failed to save: \(error.localizedDescription)"
            isSaving = false
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(AuthManager.shared)
}
