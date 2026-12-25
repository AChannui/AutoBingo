import BingoKit
import SwiftUI

/// One finished game: its name and notes, which can be changed, and how it ended.
/// Edits are saved as they're typed.
struct PastGameDetailView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let game: PastGame
    // Kept here rather than bound to the store, which trims the name and would eat spaces mid-typing.
    @State private var name: String
    @State private var notes: String
    @State private var confirmingDelete = false
    @FocusState private var isEditing: Bool

    init(game: PastGame) {
        self.game = game
        _name = State(initialValue: game.name ?? "")
        _notes = State(initialValue: game.notes)
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField(game.defaultName(), text: $name)
                    .focused($isEditing)
                    .submitLabel(.done)
            }
            Section("Notes") {
                TextField("Where you sat, what you won…", text: $notes, axis: .vertical)
                    .lineLimit(3...)
                    .focused($isEditing)
            }
            Section("Game") {
                LabeledContent("Result") { PastGameResult(game: game) }
                LabeledContent("Played", value: game.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Rule", value: game.rule.name)
                if !game.groupNames.isEmpty {
                    LabeledContent("Groups", value: game.groupNames.joined(separator: ", "))
                }
            }
            Section("Boards") {
                ForEach(game.boards) { board in
                    BoardCardView(
                        board: board,
                        marked: game.markedCells(on: board),
                        progress: game.progress(for: board),
                        lastCall: game.calls.last
                    )
                    // The gap keeps the list's rounded corners from cutting into the card's border.
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            Section("\(game.calls.count) called, in order") {
                Text(game.calls.map { BingoColumn.label(for: $0) }.joined(separator: ", "))
                    .monospacedDigit()
            }
            Section {
                Button("Delete game", role: .destructive) { confirmingDelete = true }
                    .confirmationDialog("Delete this game?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete game", role: .destructive) {
                            dismiss()
                            store.pastGames.remove(id: game.id)
                        }
                    } message: {
                        Text("Its name, notes and called numbers will be gone. Your saved boards stay.")
                    }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(game.displayName())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isEditing = false }
            }
        }
        .onChange(of: name) { store.pastGames.rename(id: game.id, to: name) }
        .onChange(of: notes) { store.pastGames.setNotes(id: game.id, to: notes) }
    }
}

#Preview {
    NavigationStack {
        PastGameDetailView(game: GameStore.preview.pastGames.games[0])
    }
    .environment(GameStore.preview)
}
