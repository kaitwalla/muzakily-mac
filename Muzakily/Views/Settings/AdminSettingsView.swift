import SwiftUI

struct AdminSettingsView: View {
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel = AdminViewModel()

    var isAdmin: Bool {
        authManager.currentUser?.isAdmin ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Library Management")
                        .font(.headline)

                    Text("Scan server library for new and updated files")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if viewModel.isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                }
            }

            if !isAdmin {
                HStack {
                    Image(systemName: "lock.fill")
                        .foregroundColor(.secondary)
                    Text("Admin access required")
                        .foregroundColor(.secondary)
                }
            } else {
                // Scan Status
                if let status = viewModel.scanStatus {
                    VStack(alignment: .leading, spacing: 8) {
                        // Progress bar if running
                        if status.isRunning {
                            VStack(alignment: .leading, spacing: 4) {
                                ProgressView(value: status.progress)

                                if let currentPath = status.currentPath {
                                    Text("Scanning: \(currentPath)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }

                        // Status message
                        HStack {
                            Image(systemName: status.isRunning ? "arrow.triangle.2.circlepath" : "checkmark.circle")
                                .foregroundColor(status.isRunning ? .accentColor : .green)

                            Text(status.statusMessage)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        // Summary
                        Text(status.summaryMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.controlBackgroundColor))
                    .cornerRadius(8)
                }

                // Actions
                HStack {
                    Button {
                        Task {
                            await viewModel.triggerScan(fullScan: false)
                        }
                    } label: {
                        Label("Quick Scan", systemImage: "magnifyingglass")
                    }
                    .disabled(viewModel.scanStatus?.isRunning ?? false)

                    Button {
                        Task {
                            await viewModel.triggerScan(fullScan: true)
                        }
                    } label: {
                        Label("Full Scan", systemImage: "arrow.clockwise")
                    }
                    .disabled(viewModel.scanStatus?.isRunning ?? false)

                    Spacer()

                    Button {
                        Task {
                            await viewModel.loadScanStatus()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain)
                }

                if let error = viewModel.error {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
        }
        .padding()
        .task {
            if isAdmin {
                await viewModel.loadScanStatus()
            }
        }
    }
}

#Preview {
    AdminSettingsView()
        .environmentObject(AuthManager.shared)
        .frame(width: 400)
}
