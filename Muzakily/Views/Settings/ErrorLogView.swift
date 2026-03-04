import SwiftUI

struct ErrorLogView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var errorManager = ErrorLogManager.shared
    @State private var showClearConfirmation = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Error Log")
                    .font(.headline)

                Spacer()

                if !errorManager.errors.isEmpty {
                    Button("Clear All") {
                        showClearConfirmation = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .confirmationDialog("Clear all errors?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
                        Button("Clear All", role: .destructive) {
                            errorManager.clearAll()
                        }
                        Button("Cancel", role: .cancel) {}
                    }
                }

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()
            .background(Color(.windowBackgroundColor))

            Divider()

            // Error list
            if errorManager.errors.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                    Text("No errors")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(errorManager.errors) { error in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(error.source)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(sourceColor(for: error.source).opacity(0.2))
                                .foregroundColor(sourceColor(for: error.source))
                                .cornerRadius(4)

                            Spacer()

                            Text(error.formattedTimestamp)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Text(error.message)
                            .font(.callout)

                        if let details = error.details {
                            Text(details)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(minWidth: 500, minHeight: 400)
        .onAppear {
            errorManager.markAsRead()
        }
    }

    private func sourceColor(for source: String) -> Color {
        switch source {
        case "Network":
            return .orange
        case "Decoding":
            return .red
        case "Auth":
            return .purple
        default:
            return .blue
        }
    }
}

#Preview {
    ErrorLogView()
}
