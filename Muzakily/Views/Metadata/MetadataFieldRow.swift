import SwiftUI

/// Reusable field row for metadata editing
/// In bulk mode, shows a checkbox to enable/disable the field
struct MetadataFieldRow: View {
    let label: String
    @Binding var value: String
    var placeholder: String = ""
    var enabled: Binding<Bool>?  // nil = always enabled (single edit mode)

    @FocusState private var isFocused: Bool

    private var isEnabled: Bool {
        enabled?.wrappedValue ?? true
    }

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox for bulk edit mode
            if let enabled = enabled {
                Toggle("", isOn: enabled)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }

            Text(label)
                .frame(width: 80, alignment: .trailing)
                .foregroundColor(isEnabled ? .primary : .secondary)

            TextField(placeholder.isEmpty ? label : placeholder, text: $value)
                .textFieldStyle(.roundedBorder)
                .disabled(!isEnabled)
                .focused($isFocused)
                .onChange(of: value) { _, newValue in
                    // Auto-enable checkbox when user types in bulk mode
                    if let enabled = enabled, !newValue.isEmpty && !enabled.wrappedValue {
                        enabled.wrappedValue = true
                    }
                }
        }
    }
}

/// Number field variant for year, track, disc
struct MetadataNumberFieldRow: View {
    let label: String
    @Binding var value: Int?
    var placeholder: String = ""
    var enabled: Binding<Bool>?

    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    private var isEnabled: Bool {
        enabled?.wrappedValue ?? true
    }

    var body: some View {
        HStack(spacing: 12) {
            if let enabled = enabled {
                Toggle("", isOn: enabled)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }

            Text(label)
                .frame(width: 80, alignment: .trailing)
                .foregroundColor(isEnabled ? .primary : .secondary)

            TextField(placeholder.isEmpty ? label : placeholder, text: $textValue)
                .textFieldStyle(.roundedBorder)
                .disabled(!isEnabled)
                .focused($isFocused)
                .onChange(of: textValue) { _, newValue in
                    // Parse to int or nil
                    if newValue.isEmpty {
                        value = nil
                    } else if let intValue = Int(newValue) {
                        value = intValue
                    }

                    // Auto-enable checkbox
                    if let enabled = enabled, !newValue.isEmpty && !enabled.wrappedValue {
                        enabled.wrappedValue = true
                    }
                }
                .onAppear {
                    textValue = value.map { String($0) } ?? ""
                }
                .onChange(of: value) { _, newValue in
                    let newTextValue = newValue.map { String($0) } ?? ""
                    if textValue != newTextValue {
                        textValue = newTextValue
                    }
                }
        }
    }
}

#Preview {
    Form {
        Section("Single Edit Mode") {
            MetadataFieldRow(label: "Title", value: .constant("Song Title"))
            MetadataNumberFieldRow(label: "Year", value: .constant(2024))
        }

        Section("Bulk Edit Mode") {
            MetadataFieldRow(
                label: "Title",
                value: .constant(""),
                placeholder: "Multiple Values",
                enabled: .constant(false)
            )
            MetadataNumberFieldRow(
                label: "Year",
                value: .constant(nil),
                placeholder: "Multiple Values",
                enabled: .constant(true)
            )
        }
    }
    .formStyle(.grouped)
    .frame(width: 400, height: 300)
}
