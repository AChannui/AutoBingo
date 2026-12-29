import BingoKit
import SwiftUI

/// Cards and groups that were put away: kept on the phone, but not listed in Cards or New game.
/// Restore them, look at them, or delete them for good.
struct ArchivedCardsView: View {
    @Environment(GameStore.self) private var store
    @State private var boardToDelete: BingoBoard?

    private var game: BingoGame { store.game }

    var body: some View {
        List {
            if !game.archivedGroups.isEmpty {
                Section {
                    ForEach(game.archivedGroups) { group in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name)
                                Text("\(group.boardIDs.count) card\(group.boardIDs.count == 1 ? "" : "s")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            restoreButton(name: group.name, boardIDs: group.boardIDs)
                        }
                    }
                } header: {
                    Text("Groups")
                } footer: {
                    Text("Restoring a group brings back all its cards.")
                }
            }

            Section {
                if game.archivedBoards.isEmpty {
                    Text("Nothing is archived.").foregroundStyle(.secondary)
                }
                ForEach(game.archivedBoards) { board in
                    NavigationLink(value: BoardsRoute.board(board.id)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(board.name)
                                let groups = game.groups(containing: board.id).map(\.name)
                                if !groups.isEmpty {
                                    Text(groups.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            restoreButton(name: board.name, boardIDs: [board.id])
                        }
                    }
                    // The row reads as one item, which hides its button from VoiceOver.
                    .accessibilityAction(named: "Restore") {
                        withAnimation { store.game.setArchived(false, boardIDs: [board.id]) }
                    }
                    .swipeActions {
                        // Red but not `.destructive`, for the same reason as in `CardsView`.
                        Button("Delete", systemImage: "trash") { boardToDelete = board }
                            .tint(.red)
                    }
                    .confirmationDialog(
                        "Delete \(board.name)?",
                        isPresented: Binding(get: { boardToDelete?.id == board.id },
                                             set: { if !$0 { boardToDelete = nil } }),
                        titleVisibility: .visible
                    ) {
                        Button("Delete card", role: .destructive) { store.removeBoard(id: board.id) }
                    } message: {
                        Text("Its numbers and photo will be removed from the phone.")
                    }
                }
            } header: {
                Text("Cards (\(game.archivedBoards.count))")
            } footer: {
                Text("A restored card goes back into its groups. It isn't put in play until you pick it.")
            }
        }
        .navigationTitle("Archived cards")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func restoreButton(name: String, boardIDs: [UUID]) -> some View {
        Button("Restore") {
            withAnimation { store.game.setArchived(false, boardIDs: boardIDs) }
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("Restore \(name)")
    }
}

/// Archives cards, asking first only if that takes one out of a game that's still going.
struct ArchiveButton: View {
    let title: String
    /// The card or group, for the question.
    let name: String
    let boardIDs: [UUID]
    @Binding var isConfirming: Bool
    /// Closes the current screen, for a group that won't be listed any more.
    var onArchive: (() -> Void)?
    @Environment(GameStore.self) private var store

    var body: some View {
        Button(title, systemImage: "archivebox") {
            if store.archivingAffectsGame(boardIDs) {
                isConfirming = true
            } else {
                store.archive(boardIDs, leaving: onArchive)
            }
        }
        .archiveConfirmation(name: name, boardIDs: boardIDs, isPresented: $isConfirming, onArchive: onArchive)
    }
}

private extension GameStore {
    /// Archives cards, closing the current screen first if asked. Changing the list behind a screen
    /// while it closes leaves the Back button stuck, so that waits for the closing to finish.
    func archive(_ boardIDs: [UUID], leaving close: (() -> Void)?) {
        guard let close else {
            withAnimation { game.setArchived(true, boardIDs: boardIDs) }
            return
        }
        close()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation { game.setArchived(true, boardIDs: boardIDs) }
        }
    }
}

extension View {
    /// "Archive Board 5?", for a card or group that's in a game that's still going.
    func archiveConfirmation(name: String, boardIDs: [UUID], isPresented: Binding<Bool>,
                             onArchive: (() -> Void)? = nil) -> some View {
        modifier(ArchiveConfirmation(name: name, boardIDs: boardIDs, isPresented: isPresented, onArchive: onArchive))
    }
}

private struct ArchiveConfirmation: ViewModifier {
    let name: String
    let boardIDs: [UUID]
    @Binding var isPresented: Bool
    let onArchive: (() -> Void)?
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content.confirmationDialog("Archive \(name)?", isPresented: $isPresented, titleVisibility: .visible) {
            Button("Archive") {
                store.archive(boardIDs, leaving: onArchive)
            }
        } message: {
            Text("You're playing it in the current game, so it will be taken out of that game. You can restore it later.")
        }
    }
}

#Preview {
    let store = GameStore.preview
    store.game.setArchived(true, boardIDs: store.game.groups[1].boardIDs)
    return NavigationStack { ArchivedCardsView() }
        .environment(store)
}
