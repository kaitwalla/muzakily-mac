import Foundation
import Combine

@MainActor
class AdminViewModel: ObservableObject {
    @Published var scanStatus: LibraryScanStatus?
    @Published var isLoading = false
    @Published var error: String?

    private var pollTimer: Timer?

    // MARK: - Scan Status

    func loadScanStatus() async {
        isLoading = true
        error = nil

        do {
            let response: LibraryScanStatusResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.adminLibraryScanStatus
            )
            scanStatus = response.data

            // Start polling if scan is running
            if response.data.isRunning {
                startPolling()
            }
        } catch {
            self.error = "Failed to load scan status: \(error.localizedDescription)"
        }

        isLoading = false
    }

    // MARK: - Trigger Scan

    func triggerScan(fullScan: Bool = false) async {
        isLoading = true
        error = nil

        do {
            let request = TriggerScanRequest(fullScan: fullScan)
            print("[AdminVM] Triggering scan with fullScan=\(fullScan)")
            let response: TriggerScanResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.adminLibraryScan,
                method: .post,
                body: request
            )
            print("[AdminVM] Scan triggered successfully: \(response.message)")

            // Start polling for updates
            startPolling()

            // Reload status
            await loadScanStatus()
        } catch let networkError as NetworkError {
            print("[AdminVM] Network error triggering scan: \(networkError)")
            switch networkError {
            case .serverError(let code, let message):
                self.error = "Server error (\(code)): \(message ?? "Unknown error")"
            case .unauthorized:
                self.error = "Unauthorized - please log in again"
            case .decodingError(let decodingError):
                self.error = "Invalid response format: \(decodingError.localizedDescription)"
            default:
                self.error = "Failed to trigger scan: \(networkError.localizedDescription)"
            }
            ErrorLogManager.shared.log("Failed to trigger library scan", details: String(describing: networkError), source: "Admin")
        } catch {
            print("[AdminVM] Error triggering scan: \(error)")
            self.error = "Failed to trigger scan: \(error.localizedDescription)"
            ErrorLogManager.shared.log("Failed to trigger library scan", details: String(describing: error), source: "Admin")
        }

        isLoading = false
    }

    // MARK: - Polling

    private func startPolling() {
        stopPolling()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.pollScanStatus()
            }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func pollScanStatus() async {
        do {
            let response: LibraryScanStatusResponse = try await APIClient.shared.request(
                endpoint: APIConfig.Endpoints.adminLibraryScanStatus
            )
            scanStatus = response.data

            // Stop polling if scan is complete
            if !response.data.isRunning {
                stopPolling()
            }
        } catch {
            // Ignore polling errors
        }
    }

    func cleanup() {
        stopPolling()
    }
}
