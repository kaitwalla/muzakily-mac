import SwiftUI

struct SmartPlaylistEditor: View {
    var playlist: Playlist?  // nil = create new, non-nil = edit existing
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel

    @State private var name = ""
    @State private var description = ""
    @State private var matchType: MatchType = .all
    @State private var rules: [EditableRule] = [EditableRule()]
    @State private var isSaving = false

    private var isEditing: Bool { playlist != nil }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(isSaving)

                Spacer()

                Text(isEditing ? "Edit Smart Playlist" : "New Smart Playlist")
                    .font(.headline)

                Spacer()

                Button(isEditing ? "Save" : "Create") {
                    savePlaylist()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || rules.isEmpty || isSaving)
            }
            .padding()

            Divider()

            // Form
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Description (optional)", text: $description)
                }

                Section("Match") {
                    Picker("Match", selection: $matchType) {
                        Text("All rules").tag(MatchType.all)
                        Text("Any rule").tag(MatchType.any)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section("Rules") {
                    ForEach($rules) { $rule in
                        RuleRow(rule: $rule, tags: libraryVM.tags)
                    }
                    .onDelete { indexSet in
                        rules.remove(atOffsets: indexSet)
                    }

                    Button {
                        rules.append(EditableRule())
                    } label: {
                        Label("Add Rule", systemImage: "plus")
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 500, height: 450)
        .onAppear {
            if let playlist = playlist {
                loadPlaylistData(playlist)
            }
        }
    }

    private func loadPlaylistData(_ playlist: Playlist) {
        name = playlist.name
        description = playlist.description ?? ""

        // Load rules from existing playlist
        if let ruleGroups = playlist.rules, let firstGroup = ruleGroups.first {
            matchType = firstGroup.logic == "or" ? .any : .all
            rules = firstGroup.rules.map { rule in
                var editable = EditableRule()
                editable.field = RuleField(rawValue: rule.field) ?? .title
                editable.op = RuleOperator(rawValue: rule.operator) ?? .contains

                // Extract value based on type
                switch rule.value {
                case .string(let str):
                    editable.value = str
                case .int(let num):
                    editable.value = String(num)
                case .double(let num):
                    editable.value = String(num)
                case .bool(let val):
                    editable.value = val ? "true" : "false"
                case .intArray(let arr):
                    if arr.count >= 2 {
                        editable.value = String(arr[0])
                        editable.valueEnd = String(arr[1])
                    }
                case .stringArray(let arr):
                    editable.value = arr.joined(separator: ", ")
                case .null:
                    editable.value = ""
                }
                return editable
            }
        }

        if rules.isEmpty {
            rules = [EditableRule()]
        }
    }

    private func buildRuleGroup() -> SmartPlaylistRuleGroup {
        SmartPlaylistRuleGroup(
            logic: matchType.rawValue,
            rules: rules.map { rule in
                let value: SmartPlaylistRuleValue
                if rule.field == .isFavorite {
                    value = .null
                } else if rule.op == .between && rule.field.isNumeric {
                    let min = Int(rule.value) ?? 0
                    let max = Int(rule.valueEnd) ?? 0
                    value = .intArray([min, max])
                } else if rule.field.isNumeric {
                    value = .int(Int(rule.value) ?? 0)
                } else {
                    value = .string(rule.value)
                }
                return SmartPlaylistRule(
                    field: rule.field.rawValue,
                    operator: rule.op.rawValue,
                    value: value
                )
            }
        )
    }

    private func savePlaylist() {
        isSaving = true
        let ruleGroup = buildRuleGroup()

        Task {
            var success = false

            if let existingPlaylist = playlist {
                // Update existing playlist
                let result = await libraryVM.updatePlaylist(
                    existingPlaylist.id,
                    name: name,
                    description: description.isEmpty ? nil : description,
                    rules: [ruleGroup]
                )
                success = result != nil
            } else {
                // Create new playlist
                let result = await libraryVM.createPlaylist(
                    name: name,
                    description: description.isEmpty ? nil : description,
                    isSmart: true,
                    rules: [ruleGroup]
                )
                success = result != nil
            }

            await MainActor.run {
                isSaving = false
                if success {
                    dismiss()
                }
            }
        }
    }
}

struct RuleRow: View {
    @Binding var rule: EditableRule
    let tags: [Tag]

    var body: some View {
        HStack(spacing: 8) {
            Picker("Field", selection: $rule.field) {
                ForEach(RuleField.allCases, id: \.self) { field in
                    Text(field.displayName).tag(field)
                }
            }
            .labelsHidden()
            .frame(width: 100)
            .onChange(of: rule.field) { _, newField in
                if !newField.availableOperators.contains(rule.op) {
                    rule.op = newField.availableOperators.first ?? .equals
                }
                // Reset value when switching to/from tag field
                if newField.isTag || rule.field.isTag {
                    rule.value = ""
                }
            }

            Picker("Operator", selection: $rule.op) {
                ForEach(rule.field.availableOperators, id: \.self) { op in
                    Text(op.displayName).tag(op)
                }
            }
            .labelsHidden()
            .frame(width: 100)

            // Use appropriate input control based on field type
            if rule.field == .isFavorite {
                // No value input needed - the operator (is/is_not) determines the logic
                Spacer()
            } else if rule.field == .tag {
                // Tag picker
                Picker("Tag", selection: $rule.value) {
                    Text("Select tag...").tag("")
                    ForEach(tags) { tag in
                        Text(tag.name).tag(tag.name)
                    }
                }
                .labelsHidden()
            } else if rule.op == .between {
                HStack(spacing: 4) {
                    TextField("Min", text: $rule.value)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 60)
                    Text("to")
                        .foregroundColor(.secondary)
                    TextField("Max", text: $rule.valueEnd)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 60)
                }
            } else {
                TextField("Value", text: $rule.value)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }
}

struct EditableRule: Identifiable {
    let id = UUID()
    var field: RuleField = .title
    var op: RuleOperator = .contains
    var value: String = ""
    var valueEnd: String = ""  // For "between" operator
}

enum MatchType: String, CaseIterable {
    case all = "and"
    case any = "or"
}

enum RuleField: String, CaseIterable {
    case title = "title"
    case artistName = "artist_name"
    case albumName = "album_name"
    case genre = "genre"
    case year = "year"
    case playCount = "play_count"
    case isFavorite = "is_favorite"
    case tag = "tag"

    var displayName: String {
        switch self {
        case .title: return "Title"
        case .artistName: return "Artist"
        case .albumName: return "Album"
        case .genre: return "Genre"
        case .year: return "Year"
        case .playCount: return "Play Count"
        case .isFavorite: return "Is Favorite"
        case .tag: return "Tag"
        }
    }

    var availableOperators: [RuleOperator] {
        switch self {
        case .title, .artistName, .albumName, .genre:
            return [.contains, .equals, .startsWith, .endsWith]
        case .year, .playCount:
            return [.equals, .greaterThan, .lessThan, .between]
        case .isFavorite:
            return [.is, .isNot]
        case .tag:
            return [.has, .hasNot]
        }
    }

    var isNumeric: Bool {
        switch self {
        case .year, .playCount:
            return true
        default:
            return false
        }
    }

    var isTag: Bool {
        self == .tag
    }
}

enum RuleOperator: String, CaseIterable {
    case contains = "contains"
    case equals = "equals"
    case startsWith = "starts_with"
    case endsWith = "ends_with"
    case greaterThan = "greater_than"
    case lessThan = "less_than"
    case between = "between"
    case `is` = "is"
    case isNot = "is_not"
    case has = "has"
    case hasNot = "has_not"

    var displayName: String {
        switch self {
        case .contains: return "contains"
        case .equals: return "is"
        case .startsWith: return "starts with"
        case .endsWith: return "ends with"
        case .greaterThan: return "is greater than"
        case .lessThan: return "is less than"
        case .between: return "is between"
        case .is: return "is"
        case .isNot: return "is not"
        case .has: return "has"
        case .hasNot: return "does not have"
        }
    }
}

#Preview {
    SmartPlaylistEditor()
        .environmentObject(LibraryViewModel())
}
