import SwiftUI

/// Tag selection component for metadata editing
/// Shows selected tags with remove buttons, plus a menu to add more
struct TagSelector: View {
    let availableTags: [Tag]
    @Binding var selectedTagIds: Set<Int>
    var enabled: Binding<Bool>?  // nil = always enabled (single edit mode)
    var showMultipleValuesIndicator: Bool = false

    private var isEnabled: Bool {
        enabled?.wrappedValue ?? true
    }

    private var selectedTags: [Tag] {
        availableTags.filter { selectedTagIds.contains($0.id) }
    }

    private var unselectedTags: [Tag] {
        availableTags.filter { !selectedTagIds.contains($0.id) }
    }

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox for bulk edit mode
            if let enabled = enabled {
                Toggle("", isOn: enabled)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }

            Text("Tags")
                .frame(width: 80, alignment: .trailing)
                .foregroundColor(isEnabled ? .primary : .secondary)

            // Selected tags + add button
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    // "Multiple Values" indicator for bulk mode
                    if showMultipleValuesIndicator && selectedTagIds.isEmpty && isEnabled {
                        Text("Multiple Values")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(.controlBackgroundColor))
                            .cornerRadius(4)
                    }

                    // Selected tags
                    ForEach(selectedTags) { tag in
                        TagChip(tag: tag, isEnabled: isEnabled) {
                            withAnimation {
                                selectedTagIds.remove(tag.id)
                                autoEnableIfNeeded()
                            }
                        }
                    }

                    // Add tag menu
                    if isEnabled && !unselectedTags.isEmpty {
                        Menu {
                            ForEach(unselectedTags) { tag in
                                Button(tag.name) {
                                    withAnimation {
                                        selectedTagIds.insert(tag.id)
                                        autoEnableIfNeeded()
                                    }
                                }
                            }
                        } label: {
                            Label("Add Tag", systemImage: "plus.circle")
                                .font(.caption)
                        }
                        .menuStyle(.borderlessButton)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func autoEnableIfNeeded() {
        if let enabled = enabled, !enabled.wrappedValue {
            enabled.wrappedValue = true
        }
    }
}

/// Individual tag chip with remove button
struct TagChip: View {
    let tag: Tag
    let isEnabled: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            // Color dot
            if let colorHex = tag.color {
                Circle()
                    .fill(Color(hex: colorHex) ?? .gray)
                    .frame(width: 8, height: 8)
            }

            Text(tag.name)
                .font(.caption)

            if isEnabled {
                Button {
                    onRemove()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(4)
        .opacity(isEnabled ? 1 : 0.6)
    }
}

// MARK: - Color Extension

extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0

        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else {
            return nil
        }

        let r = Double((rgb & 0xFF0000) >> 16) / 255.0
        let g = Double((rgb & 0x00FF00) >> 8) / 255.0
        let b = Double(rgb & 0x0000FF) / 255.0

        self.init(red: r, green: g, blue: b)
    }
}

#Preview {
    let sampleTags = [
        Tag(id: 1, name: "Rock", slug: "rock", color: "#FF5733", songCount: 10, parentId: nil, children: nil, createdAt: nil, updatedAt: nil),
        Tag(id: 2, name: "Pop", slug: "pop", color: "#3498DB", songCount: 20, parentId: nil, children: nil, createdAt: nil, updatedAt: nil),
        Tag(id: 3, name: "Jazz", slug: "jazz", color: "#9B59B6", songCount: 5, parentId: nil, children: nil, createdAt: nil, updatedAt: nil)
    ]

    Form {
        Section("Single Edit Mode") {
            TagSelector(
                availableTags: sampleTags,
                selectedTagIds: .constant([1, 2])
            )
        }

        Section("Bulk Edit Mode - Enabled") {
            TagSelector(
                availableTags: sampleTags,
                selectedTagIds: .constant([1]),
                enabled: .constant(true)
            )
        }

        Section("Bulk Edit Mode - Disabled (Multiple Values)") {
            TagSelector(
                availableTags: sampleTags,
                selectedTagIds: .constant([]),
                enabled: .constant(false),
                showMultipleValuesIndicator: true
            )
        }
    }
    .formStyle(.grouped)
    .frame(width: 500, height: 300)
}
