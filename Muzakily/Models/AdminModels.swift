import Foundation

struct LibraryScanStatus: Codable {
    let isRunning: Bool
    let progress: Double
    let currentPath: String?
    let scannedCount: Int
    let addedCount: Int
    let updatedCount: Int
    let removedCount: Int
    let errorCount: Int
    let startedAt: String?
    let completedAt: String?
    let lastScanAt: String?

    enum CodingKeys: String, CodingKey {
        case isRunning = "is_running"
        case progress
        case currentPath = "current_path"
        case scannedCount = "scanned_count"
        case addedCount = "added_count"
        case updatedCount = "updated_count"
        case removedCount = "removed_count"
        case errorCount = "error_count"
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case lastScanAt = "last_scan_at"
    }

    var statusMessage: String {
        if isRunning {
            return "Scanning: \(scannedCount) files processed"
        } else if let completed = completedAt {
            return "Last scan completed: \(completed)"
        } else if let lastScan = lastScanAt {
            return "Last scan: \(lastScan)"
        } else {
            return "No scan has been run yet"
        }
    }

    var summaryMessage: String {
        "Added: \(addedCount), Updated: \(updatedCount), Removed: \(removedCount), Errors: \(errorCount)"
    }
}

struct LibraryScanStatusResponse: Codable {
    let data: LibraryScanStatus
}

struct TriggerScanRequest: Codable {
    let fullScan: Bool

    enum CodingKeys: String, CodingKey {
        case fullScan = "full_scan"
    }
}

struct TriggerScanResponse: Codable {
    let message: String
}
