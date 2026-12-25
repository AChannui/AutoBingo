import BingoKit
import SwiftUI

/// Every pattern: favorites first, then the person's own, then the cruise library. Tap one to
/// star it, edit it (the original, by default), copy it, or remove it. With `onPick`, it's the
/// "Choose from Patterns" list of game setup and a tap picks the pattern instead.
struct PatternsView: View {
    var currentID: UUID?
    var onPick: ((SavedPattern) -> Void)?

    @Environment(GameStore.self) private var store
    @State private var detail: SavedPattern?
    @State private var creating = false

    private var library: SavedPatternList { store.savedPatterns }
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if onPick == nil {
                    Text("Tap a pattern to star it, edit it or make a copy. Starred ones are listed first when you start a game.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !library.favorites.isEmpty {
                    section("Favorites", library.favorites)
                }
                if library.patterns.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        header("My patterns")
                        Text("Patterns you make or copy show up here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    section("My patterns", library.patterns)
                }
                ForEach(library.librarySections) { section($0.title, $0.patterns) }
                if !library.hiddenBuiltIns.isEmpty && onPick == nil {
                    hiddenSection
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(onPick == nil ? "Patterns" : "Choose a pattern")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New pattern", systemImage: "plus") { creating = true }
            }
        }
        .sheet(item: $detail) { pattern in
            PatternDetailSheet(id: pattern.id)
        }
        .sheet(isPresented: $creating) {
            RuleSetupView(mode: .pattern(title: "New pattern", initial: .fiveInARow) { rule in
                guard store.savedPatterns.pattern(named: rule.name) == nil else { return false }
                let saved = store.savedPatterns.save(rule)
                onPick?(saved)
                return true
            })
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.title3.weight(.bold))
    }

    private func section(_ title: String, _ patterns: [SavedPattern]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(title)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(patterns) { tile($0) }
            }
        }
    }

    private func tile(_ pattern: SavedPattern) -> some View {
        let isCurrent = pattern.id == currentID
        return Button {
            if let onPick { onPick(pattern) } else { detail = pattern }
        } label: {
            VStack(spacing: 6) {
                PatternThumbnail(rule: pattern.rule)
                    .frame(width: 56)
                    .padding(.top, 6)
                Text(pattern.name)
                    .font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .foregroundStyle(.primary)
                if library.isEdited(pattern.id) {
                    Text("EDITED")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.warning)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isCurrent ? Color.accentColor : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if library.isFavorite(pattern.id) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                        .padding(6)
                        .accessibilityLabel("Favorite")
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var hiddenSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Removed")
            VStack(spacing: 0) {
                ForEach(Array(library.hiddenBuiltIns.enumerated()), id: \.element.id) { index, pattern in
                    if index > 0 { Divider().padding(.leading, 56) }
                    HStack(spacing: 12) {
                        PatternThumbnail(rule: pattern.rule).frame(width: 32)
                        Text(pattern.name)
                        Spacer()
                        Button("Bring back") { store.savedPatterns.showBuiltIn(pattern.id) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    .padding(12)
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
        }
    }
}

/// One pattern: its picture and the things you can do with it.
private struct PatternDetailSheet: View {
    let id: UUID
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editingID: UUID?
    @State private var confirmingRemove = false

    var body: some View {
        let library = store.savedPatterns
        NavigationStack {
            if let pattern = library.pattern(id: id) {
                let isBuiltIn = library.isBuiltIn(id)
                List {
                    Section {
                        VStack(spacing: 10) {
                            PatternThumbnail(rule: pattern.rule).frame(width: 120)
                            Text(pattern.rule.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }

                    Section {
                        Toggle(isOn: Binding(
                            get: { store.savedPatterns.isFavorite(id) },
                            set: { store.savedPatterns.setFavorite(id, $0) }
                        )) {
                            Label("Favorite", systemImage: "star")
                        }
                    } footer: {
                        Text("Favorites are listed first when you start a game.")
                    }

                    Section {
                        if pattern.isDefault {
                            Text("Five in a row is the rule every new game starts with, so it can't be changed or removed. Make a copy to change it.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Button("Edit", systemImage: "pencil") { editingID = id }
                        }
                        Button("Make a copy", systemImage: "plus.square.on.square") {
                            if let copy = store.savedPatterns.copy(id: id) { editingID = copy.id }
                        }
                        if isBuiltIn && library.isEdited(id) {
                            Button("Restore cruise original", systemImage: "arrow.counterclockwise") {
                                store.savedPatterns.restoreBuiltIn(id)
                            }
                        }
                    } footer: {
                        if !pattern.isDefault {
                            Text(isBuiltIn
                                 ? "Edit changes this pattern. You can restore the cruise original later."
                                 : "Edit changes this pattern. Make a copy to keep this one as it is.")
                        }
                    }

                    if !pattern.isDefault {
                        Section {
                            Button(isBuiltIn ? "Remove from list" : "Delete pattern", role: .destructive) {
                                confirmingRemove = true
                            }
                            .confirmationDialog(isBuiltIn ? "Remove \(pattern.name)?" : "Delete \(pattern.name)?",
                                                isPresented: $confirmingRemove, titleVisibility: .visible) {
                                Button(isBuiltIn ? "Remove" : "Delete", role: .destructive) {
                                    dismiss()
                                    Task { store.savedPatterns.removeFromLibrary(id: id) }
                                }
                            }
                        } footer: {
                            if isBuiltIn { Text("You can bring it back from the bottom of Patterns.") }
                        }
                    }
                }
                .navigationTitle(pattern.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
                .sheet(item: Binding(get: { editingID.map(EditingPattern.init) }, set: { editingID = $0?.id })) { editing in
                    if let current = store.savedPatterns.pattern(id: editing.id) {
                        RuleSetupView(mode: .pattern(title: "Edit pattern", initial: current.rule) { rule in
                            store.savedPatterns.update(id: editing.id, rule: rule)
                        })
                    }
                }
            } else {
                ContentUnavailableView("Pattern removed", systemImage: "square.grid.2x2")
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct EditingPattern: Identifiable {
    let id: UUID
}
