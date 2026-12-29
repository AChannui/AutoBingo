import BingoKit
import SwiftUI

/// Add and manage saved cards: scan a sheet of 6, scan or type single cards, make and edit
/// groups, and check every card. Groups and cards show whether they're ready to play.
struct CardsView: View {
    @Environment(GameStore.self) private var store
    @State private var path: [BoardsRoute] = []
    @State private var sheetPhoto: CroppedPhoto?
    @State private var boardToDelete: BingoBoard?
    @State private var openRoute: BoardsRoute?
    /// The card or group being archived out of a game that's still going, while asking about it.
    @State private var archiveToConfirm: UUID?
    @AppStorage(CardNumberSetting.key) private var readsCardNumbers = true

    private var game: BingoGame { store.game }

    var body: some View {
        @Bindable var store = store

        List {
            Section {
                PhotoCaptureButtons(cameraTitle: "Scan a sheet", libraryTitle: "Choose a sheet photo") {
                    sheetPhoto = $0
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                Text("Sheet of 6")
            } footer: {
                Text("One photo of 6 cards, 3 on the left and 3 on the right. Each column of 3 becomes a group.")
            }

            Section {
                VStack(spacing: 8) {
                    BulkScanButtons { photos in store.addBoards(from: photos) }
                    Button {
                        let board = BingoBoard(name: store.game.nextBoardName())
                        store.game.addBoard(board)
                        openRoute = .board(board.id)
                    } label: {
                        Label("Type one in", systemImage: "keyboard")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                Text("Single cards")
            } footer: {
                Text("Photograph cards one after another, or pick several photos at once.")
            }

            Section {
                Toggle("Read card numbers", isOn: $readsCardNumbers)
            } footer: {
                Text("Scanning also saves the small number printed in the FREE space, so you can tell which paper card won.")
            }

            Section {
                ForEach(game.unarchivedGroups) { group in
                    let boardIDs = game.boards(in: group).map(\.id)
                    NavigationLink(value: BoardsRoute.group(group.id)) { GroupStatusRow(group: group) }
                        .swipeActions {
                            if !boardIDs.isEmpty { archiveAction(group.id, boardIDs: boardIDs) }
                        }
                        .archiveConfirmation(name: group.name, boardIDs: boardIDs, isPresented: isConfirmingArchive(group.id))
                }
                Button("New group", systemImage: "folder.badge.plus") {
                    let id = store.game.addGroup(name: store.game.nextGroupName(), boardIDs: [])
                    openRoute = .group(id)
                }
            } header: {
                Text("Groups")
            } footer: {
                Text("Tap a group to rename it, pick its cards, or play it. A card can be in more than one group.")
            }

            Section {
                if game.unarchivedBoards.isEmpty {
                    Text(game.boards.isEmpty
                         ? "No cards yet. Scan a sheet or a single card above."
                         : "All your cards are archived.")
                        .foregroundStyle(.secondary)
                }
                ForEach(game.unarchivedBoards) { board in
                    NavigationLink(value: BoardsRoute.board(board.id)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(board.name)
                                let details = (board.cardNumber.map { ["No. \($0)"] } ?? [])
                                    + game.groups(containing: board.id).map(\.name)
                                if !details.isEmpty {
                                    Text(details.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            BoardStatusLabel(board: board)
                        }
                    }
                    .swipeActions {
                        archiveAction(board.id, boardIDs: [board.id])
                        // Red but not `.destructive`: that role makes the list remove the row straight
                        // away, which also closes the question attached to it.
                        Button("Delete", systemImage: "trash") { boardToDelete = board }
                            .tint(.red)
                    }
                    .archiveConfirmation(name: board.name, boardIDs: [board.id], isPresented: isConfirmingArchive(board.id))
                    // On the row, so the question pops up next to the card being deleted.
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
                Text("All cards (\(game.unarchivedBoards.count))")
            } footer: {
                if !game.unarchivedBoards.isEmpty {
                    Text("Swipe left on a card or group to archive it. Archived ones are kept, but aren't listed here or in New game.")
                }
            }

            if !game.archivedBoards.isEmpty {
                Section {
                    NavigationLink(value: BoardsRoute.archive) {
                        LabeledContent {
                            Text("\(game.archivedBoards.count)")
                        } label: {
                            Label("Archived cards", systemImage: "archivebox")
                        }
                    }
                }
            }
        }
        .navigationTitle("Cards")
        .navigationDestination(item: $openRoute) { destination(for: $0) }
        .navigationDestination(for: BoardsRoute.self) { destination(for: $0) }
        .sheet(item: $sheetPhoto) { SheetReviewView(photo: $0) }
        .task {
            BoardPhotoStore.removePhotos(except: store.game.boards.map(\.id))
            let demoPhotos = DemoLaunch.takeBulkBoardImages()
            if !demoPhotos.isEmpty { store.addBoards(from: demoPhotos.map { CroppedPhoto(original: $0) }) }
            if let image = DemoLaunch.takeSheetImage() { sheetPhoto = CroppedPhoto(original: image) }
            if DemoLaunch.shouldOpenDemoBoard() {
                if store.game.boards.isEmpty { store.game.addBoard(BingoBoard(name: "Board 1"), active: true) }
                if let first = store.game.boards.first { openRoute = .board(first.id) }
            }
        }
    }

    private func isConfirmingArchive(_ id: UUID) -> Binding<Bool> {
        Binding(get: { archiveToConfirm == id }, set: { if !$0 { archiveToConfirm = nil } })
    }

    /// Archives straight away, as it's easy to undo, unless it changes a game that's still going.
    private func archiveAction(_ id: UUID, boardIDs: [UUID]) -> some View {
        Button("Archive", systemImage: "archivebox") {
            if store.archivingAffectsGame(boardIDs) {
                archiveToConfirm = id
            } else {
                withAnimation { store.game.setArchived(true, boardIDs: boardIDs) }
            }
        }
        .tint(.indigo)
    }

    @ViewBuilder
    private func destination(for route: BoardsRoute) -> some View {
        @Bindable var store = store
        switch route {
        case .board(let id):
            if let index = store.game.boards.firstIndex(where: { $0.id == id }) {
                BoardEditorView(board: $store.game.boards[index])
            }
        case .group(let id):
            if let index = store.game.groups.firstIndex(where: { $0.id == id }) {
                GroupEditorView(group: $store.game.groups[index])
            }
        case .archive:
            ArchivedCardsView()
        }
    }
}

/// A group's name, size and whether its cards are ready to play.
private struct GroupStatusRow: View {
    let group: BoardGroup
    @Environment(GameStore.self) private var store

    var body: some View {
        let count = store.game.boards(in: group).count
        let needsReview = store.boardsNeedingReview(in: group).count
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                Text("\(count) card\(count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            GroupReviewBadge(cardCount: count, needsReview: needsReview)
        }
    }
}

/// "Ready" or "N needs review" for a group.
struct GroupReviewBadge: View {
    let cardCount: Int
    let needsReview: Int

    var body: some View {
        if cardCount == 0 {
            Text("Empty").foregroundStyle(.secondary)
        } else if needsReview == 0 {
            Label("Ready", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.success)
        } else {
            Label("\(needsReview) needs review", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.warning)
        }
    }
}
