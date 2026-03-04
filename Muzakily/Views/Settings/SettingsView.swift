import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var libraryVM: LibraryViewModel

    @State private var serverURL: String = ""
    @State private var showSaveConfirmation = false
    @State private var isSaving = false
    @State private var error: String?
    @State private var showClearCacheConfirmation = false
    @State private var isResyncing = false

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

                // Local Library Section
                Section {
                    LocalLibrarySettingsView()
                } header: {
                    Label("Local Library", systemImage: "folder")
                }

                // Device Sync Section
                Section {
                    DeviceSyncSettingsView()
                        .environmentObject(libraryVM)
                } header: {
                    Label("Device Sync", systemImage: "externaldrive")
                }

                // Admin Section (only shown to admins)
                if authManager.currentUser?.isAdmin ?? false {
                    Section {
                        AdminSettingsView()
                    } header: {
                        Label("Admin", systemImage: "person.badge.key")
                    }
                }

                // Audio Quality Section
                Section {
                    AudioQualitySettingsView()
                } header: {
                    Label("Audio Quality", systemImage: "waveform")
                }

                // Streaming Cache Section
                Section {
                    StreamingCacheSettingsView()
                } header: {
                    Label("Streaming Cache", systemImage: "arrow.down.circle")
                }

                // Cache Section
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            if isResyncing {
                                Button("Cancel Sync", role: .destructive) {
                                    libraryVM.cancelSync()
                                    isResyncing = false
                                }

                                if let progress = libraryVM.syncProgress {
                                    Text(progress.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                ProgressView()
                                    .scaleEffect(0.7)
                                    .padding(.leading, 4)
                            } else {
                                Button("Clear Cache & Resync Library", role: .destructive) {
                                    showClearCacheConfirmation = true
                                }
                            }
                        }
                    }

                    Text("This will delete your local library cache and re-download all data from the server.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Label("Library Cache", systemImage: "arrow.triangle.2.circlepath")
                }
                .confirmationDialog(
                    "Clear Cache & Resync?",
                    isPresented: $showClearCacheConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Clear & Resync", role: .destructive) {
                        clearCacheAndResync()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This will delete your local library cache and re-download all data from the server.")
                }

                // Error Log Section
                Section {
                    ErrorLogSettingsRow()
                } header: {
                    Label("Error Log", systemImage: "exclamationmark.triangle")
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
        .frame(width: 500, height: 1000)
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

    private func clearCacheAndResync() {
        guard !isResyncing else { return }
        isResyncing = true

        Task {
            await libraryVM.clearSyncState()
            await libraryVM.sync()
            await MainActor.run {
                isResyncing = false
                if let syncError = libraryVM.error {
                    error = "Sync failed: \(syncError)"
                }
            }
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

// MARK: - Error Log Row

struct ErrorLogSettingsRow: View {
    @ObservedObject var errorManager = ErrorLogManager.shared
    @State private var showErrorLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("\(errorManager.errors.count) errors logged")
                            .font(.subheadline)

                        if errorManager.hasUnreadErrors {
                            Circle()
                                .fill(.red)
                                .frame(width: 8, height: 8)
                        }
                    }

                    if let lastError = errorManager.errors.first {
                        Text("Latest: \(lastError.message)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Button("View Log") {
                    showErrorLog = true
                }
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showErrorLog) {
            ErrorLogView()
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(AuthManager.shared)
        .environmentObject(LibraryViewModel())
}
