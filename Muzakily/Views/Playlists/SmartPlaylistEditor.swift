import SwiftUI

struct SmartPlaylistEditor: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var libraryVM: LibraryViewModel

    @State private var name = ""
    @State private var description = ""
    @State private var matchType: MatchType = .all
    @State private var rules: [EditableRule] = [EditableRule()]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Text("New Smart Playlist")
                    .font(.headline)

                Spacer()

                Button("Create") {
                    createPlaylist()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || rules.isEmpty)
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
                        RuleRow(rule: $rule)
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
    }

    private func createPlaylist() {
        let smartRules = SmartPlaylistRules(
            matchType: matchType.rawValue,
            rules: rules.map { rule in
                SmartPlaylistRule(
                    field: rule.field.rawValue,
                    operator: rule.op.rawValue,
                    value: rule.value
                )
            }
        )

        Task {
            let result = await libraryVM.createPlaylist(
                name: name,
                description: description.isEmpty ? nil : description,
                isSmart: true,
                rules: smartRules
            )
            if result != nil {
                await MainActor.run {
                    dismiss()
                }
            }
        }
    }
}

struct RuleRow: View {
    @Binding var rule: EditableRule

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
            }

            Picker("Operator", selection: $rule.op) {
                ForEach(rule.field.availableOperators, id: \.self) { op in
                    Text(op.displayName).tag(op)
                }
            }
            .labelsHidden()
            .frame(width: 100)

            TextField("Value", text: $rule.value)
                .textFieldStyle(.roundedBorder)
        }
    }
}

struct EditableRule: Identifiable {
    let id = UUID()
    var field: RuleField = .title
    var op: RuleOperator = .contains
    var value: String = ""
}

enum MatchType: String, CaseIterable {
    case all = "all"
    case any = "any"
}

enum RuleField: String, CaseIterable {
    case title = "title"
    case artist = "artist"
    case album = "album"
    case genre = "genre"
    case year = "year"
    case playCount = "play_count"
    case rating = "rating"

    var displayName: String {
        switch self {
        case .title: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .genre: return "Genre"
        case .year: return "Year"
        case .playCount: return "Play Count"
        case .rating: return "Rating"
        }
    }

    var availableOperators: [RuleOperator] {
        switch self {
        case .title, .artist, .album, .genre:
            return [.contains, .doesNotContain, .equals, .startsWith, .endsWith]
        case .year, .playCount, .rating:
            return [.equals, .greaterThan, .lessThan, .greaterOrEqual, .lessOrEqual]
        }
    }
}

enum RuleOperator: String, CaseIterable {
    case contains = "contains"
    case doesNotContain = "does_not_contain"
    case equals = "equals"
    case startsWith = "starts_with"
    case endsWith = "ends_with"
    case greaterThan = "greater_than"
    case lessThan = "less_than"
    case greaterOrEqual = "greater_or_equal"
    case lessOrEqual = "less_or_equal"

    var displayName: String {
        switch self {
        case .contains: return "contains"
        case .doesNotContain: return "does not contain"
        case .equals: return "is"
        case .startsWith: return "starts with"
        case .endsWith: return "ends with"
        case .greaterThan: return "is greater than"
        case .lessThan: return "is less than"
        case .greaterOrEqual: return "is at least"
        case .lessOrEqual: return "is at most"
        }
    }
}

#Preview {
    SmartPlaylistEditor()
        .environmentObject(LibraryViewModel())
}
