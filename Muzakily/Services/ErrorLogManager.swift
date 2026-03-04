import Foundation

struct ErrorLogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let message: String
    let details: String?
    let source: String

    var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        return formatter.string(from: timestamp)
    }
}

@MainActor
final class ErrorLogManager: ObservableObject {
    static let shared = ErrorLogManager()

    @Published var errors: [ErrorLogEntry] = []
    @Published var hasUnreadErrors = false

    private let maxErrors = 100

    private init() {}

    func log(_ message: String, details: String? = nil, source: String = "App") {
        let entry = ErrorLogEntry(
            timestamp: Date(),
            message: message,
            details: details,
            source: source
        )

        errors.insert(entry, at: 0)
        hasUnreadErrors = true

        // Trim old errors
        if errors.count > maxErrors {
            errors = Array(errors.prefix(maxErrors))
        }

        // Also print to console
        print("[\(source)] \(message)")
        if let details = details {
            print("  Details: \(details)")
        }
    }

    func logNetworkError(_ error: Error, endpoint: String) {
        log(
            "Network request failed: \(endpoint)",
            details: error.localizedDescription,
            source: "Network"
        )
    }

    func logDecodingError(_ error: Error, endpoint: String) {
        log(
            "Failed to decode response from: \(endpoint)",
            details: String(describing: error),
            source: "Decoding"
        )
    }

    func markAsRead() {
        hasUnreadErrors = false
    }

    func clearAll() {
        errors.removeAll()
        hasUnreadErrors = false
    }
}
