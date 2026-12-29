import BingoKit
import SwiftUI

/// Name a group, choose which saved boards are in it, scan new cards straight into it,
/// and put the whole group into (or out of) play.
struct GroupEditorView: View {
    @Binding var group: BoardGroup
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var confirmingArchive = false
    @State private var openBoardID: UUID?

    var body: some View {
        let game = store.game
        let state = game.playState(of: group)
        let members = game.boards(in: group)
        let others = game.unarchivedBoards.filter { !group.contains($0.id) }

        let needsReview = store.boardsNeedingReview(in: group)

        List {
            Section {
                TextField("Group name", text: $group.name)
                    .font(.title3.weight(.semibold))
            }

            if !needsReview.isEmpty {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(needsReview.count == 1 ? "1 card needs review" : "\(needsReview.count) cards need review")
                                .fontWeight(.semibold)
                            Text("Check \(needsReview.map(reviewNote).formatted(.list(type: .and))) before you play, so no number is missed.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.warning)
                    }
                }
            }

            Section {
                playButtons(state: state, isEmpty: members.isEmpty)
            } footer: {
                Text(footer(for: state))
            }

            Section {
                BulkScanButtons { photos in store.addBoards(from: photos, toGroup: group.id) }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                Text("New cards scanned here are saved and added to \(group.name).")
            }

            Section {
                if members.isEmpty {
                    Text("Tap a board below to add it.")
                        .foregroundStyle(.secondary)
                }
                ForEach(members) { memberRow($0, included: true) }
            } header: {
                Text("In this group (\(members.count))")
            } footer: {
                let archived = group.boardIDs.count - members.count
                if archived > 0 {
                    Text("\(archived) archived card\(archived == 1 ? " isn't" : "s aren't") shown. Restore \(archived == 1 ? "it" : "them") from Archived cards in Cards.")
                }
            }

            if !others.isEmpty {
                Section("Other saved boards") {
                    ForEach(others) { memberRow($0, included: false) }
                }
            }

            if !members.isEmpty {
                Section {
                    // Leaves the screen first, as an archived group is no longer listed.
                    ArchiveButton(title: "Archive group", name: group.name, boardIDs: members.map(\.id),
                                  isConfirming: $confirmingArchive) { dismiss() }
                } footer: {
                    Text("Puts the group and its cards away without deleting them. Cards that are also in another group are hidden there too.")
                }
            }

            Section {
                Button("Delete group", role: .destructive) { confirmingDelete = true }
                    .confirmationDialog("Delete \(group.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete group", role: .destructive) {
                            let id = group.id
                            dismiss()
                            // Remove after leaving, so this screen's binding never points at a missing group.
                            Task { store.game.removeGroup(id: id) }
                        }
                    } message: {
                        Text("Its boards stay saved.")
                    }
            } footer: {
                Text("Deleting a group keeps its boards.")
            }
        }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openBoardID) { id in
            @Bindable var store = store
            if let index = store.game.boards.firstIndex(where: { $0.id == id }) {
                BoardEditorView(board: $store.game.boards[index])
            }
        }
    }

    @ViewBuilder
    private func playButtons(state: BingoGame.GroupPlayState, isEmpty: Bool) -> some View {
        if state == .playing {
            stopButton(systemImage: "stop.fill")
        } else {
            Button("Play only this group", systemImage: "play.fill") {
                store.game.playGroup(id: group.id)
            }
            .disabled(isEmpty)
            if state != .playingWithOthers {
                Button("Add to cards playing", systemImage: "plus.circle") {
                    store.game.playGroup(id: group.id, replacingActive: false)
                }
                .disabled(isEmpty)
            }
            if state != .notPlaying {
                stopButton(systemImage: "stop")
            }
        }
    }

    private func stopButton(systemImage: String) -> some View {
        Button(role: .destructive) {
            store.game.stopPlayingGroup(id: group.id)
        } label: {
            Label("Stop playing this group", systemImage: systemImage)
                .foregroundStyle(.red)
        }
    }

    private func footer(for state: BingoGame.GroupPlayState) -> String {
        switch state {
        case .notPlaying: "None of these boards are playing."
        case .partlyPlaying: "Some of these boards are playing."
        case .playingWithOthers: "All of these boards are playing, along with others."
        case .playing: "Exactly this group is playing."
        }
    }

    /// "Board 5 (2 squares)", for the review banner.
    private func reviewNote(_ board: BingoBoard) -> String {
        if board.isEmpty { return "\(board.name) (empty)" }
        let count = store.reviewCount(for: board)
        return "\(board.name) (\(count) square\(count == 1 ? "" : "s"))"
    }

    /// Tapping the row puts the card in or out of the group; the button at its end opens the card.
    private func memberRow(_ board: BingoBoard, included: Bool) -> some View {
        HStack(spacing: 12) {
            membershipButton(board, included: included)
            Button { openBoardID = board.id } label: {
                Image(systemName: "info.circle")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(minWidth: 32, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(board.name)")
        }
    }

    private func membershipButton(_ board: BingoBoard, included: Bool) -> some View {
        Button {
            withAnimation { store.game.setBoard(board.id, inGroup: group.id, !included) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: included ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(included ? Color.accentColor : .secondary)
                Text(board.name)
                    .foregroundStyle(.primary)
                if store.game.isActive(board.id) {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundStyle(.success)
                        .accessibilityLabel("Playing")
                }
                Spacer()
                BoardStatusLabel(board: board)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(included ? "Remove \(board.name) from group" : "Add \(board.name) to group")
    }
}
