import BingoKit
import SwiftUI

/// Pick a pattern to play: one the person saved earlier, or a common cruise pattern.
/// Picking hands the whole rule back (shape, placement, count) and closes the list.
struct PatternPickerView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The rule on the Winning rule screen right now, so its row can be ticked.
    var current: WinningRule? = nil
    let onPick: (WinningRule) -> Void

    @State private var renaming: SavedPattern?
    @State private var newName = ""

    var body: some View {
                List {
            if !store.savedPatterns.favorites.isEmpty {
                Section("Favorites") {
                    ForEach(store.savedPatterns.favorites) { row($0) }
                }
            }

            Section {
                if store.savedPatterns.patterns.isEmpty {
                    Text("Patterns you save on the Winning rule screen show up here, ready for the next game.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(store.savedPatterns.patterns) { pattern in
                    row(pattern)
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.savedPatterns.remove(id: pattern.id)
                            }
                            Button("Rename", systemImage: "pencil") {
                                newName = pattern.name
                                renaming = pattern
                            }
                            .tint(.accentColor)
                        }
                }
            } header: {
                Text("My patterns")
            } footer: {
                if !store.savedPatterns.patterns.isEmpty {
                    Text("Swipe left on a pattern to rename or delete it.")
                }
            }

            ForEach(store.savedPatterns.librarySections) { section in
                Section(section.title) {
                    ForEach(section.patterns) { row($0) }
                }
            }
        }
        .navigationTitle("Patterns")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rename pattern", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let renaming { store.savedPatterns.rename(id: renaming.id, to: newName) }
            }
            .disabled(!canRename)
        } message: {
            if !canRename && !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Another saved pattern already has that name.")
            }
        }
    }

    private var canRename: Bool {
        guard let renaming, !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let other = store.savedPatterns.pattern(named: newName)
        return other == nil || other?.id == renaming.id
    }

    /// Same pattern and count as the rule being set up. The name is left out, so a cruise pattern
    /// saved under another name is ticked in both places.
    private func isCurrent(_ pattern: SavedPattern) -> Bool {
        guard let current else { return false }
        return pattern.rule.pattern == current.pattern && pattern.rule.occurrence == current.occurrence
    }

    private func row(_ pattern: SavedPattern) -> some View {
        Button {
            onPick(pattern.rule)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                PatternThumbnail(rule: pattern.rule)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pattern.name)
                        .foregroundStyle(.primary)
                    Text(pattern.rule.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isCurrent(pattern) {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .accessibilityAddTraits(isCurrent(pattern) ? .isSelected : [])
        .accessibilityHint("Uses this pattern for the game")
    }
}

/// A small picture of a rule: the drawn shape, the chosen columns, or an example line.
struct PatternThumbnail: View {
    let rule: WinningRule

    var body: some View {
        let cells = Self.cells(for: rule)
        FiveByFiveGrid(showsHeader: false, spacing: 1.5) { cell in
            RoundedRectangle(cornerRadius: 1.5)
                .fill(cells.contains(cell) ? Color.accentColor : Color(.tertiarySystemFill))
                .aspectRatio(1, contentMode: .fit)
        }
        .accessibilityHidden(true)
    }

    static func cells(for rule: WinningRule) -> Set<Cell> {
        let size = Cell.gridSize
        switch rule.pattern {
        case .line(let includeDiagonals):
            var cells = Set((0..<size).map { Cell(size / 2, $0) })
            if includeDiagonals { cells.formUnion((0..<size).map { Cell($0, $0) }) }
            return cells
        case .columns(let columns):
            return Set(columns.flatMap { column in (0..<size).map { Cell($0, column.rawValue) } })
        case .shape(let shape, let placement, _):
            // Corner rules show the shape tucked into a chosen corner; others show it as drawn.
            if case .corners = placement { return rule.placements.first ?? shape.cells }
            return shape.cells
        }
    }
}

#Preview {
    NavigationStack {
        PatternPickerView(current: .fiveInARow) { _ in }
    }
    .environment(GameStore.preview)
}
