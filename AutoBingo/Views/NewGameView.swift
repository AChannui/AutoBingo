import BingoKit
import SwiftUI

/// Set up a game: pick whole groups or single cards, then the rule. Five in a row is picked every
/// time this opens; favorite patterns come next, and any other pattern is one tap away.
struct NewGameView: View {
    /// Called after the game is set up, to open the play screen.
    let onStart: () -> Void

    @Environment(GameStore.self) private var store
    @State private var picked: [UUID] = []
    @State private var ruleID = SavedPattern.defaultPatternID
    /// Patterns picked from the full list or made here, shown under the favorites.
    @State private var extraRuleIDs: [UUID] = []
    @State private var freeCenter = true
    @State private var showingPatterns = false
    @State private var showingNewRule = false
    @State private var hasLoaded = false

    private var game: BingoGame { store.game }
    private var library: SavedPatternList { store.savedPatterns }

    private var ruleChoices: [SavedPattern] {
        var seen = Set<UUID>()
        let ids = [SavedPattern.defaultPatternID] + library.favorites.map(\.id) + extraRuleIDs
        return ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return library.pattern(id: id)
        }
    }

    private var chosenRule: WinningRule {
        library.pattern(id: ruleID)?.rule ?? .fiveInARow
    }

    var body: some View {
        List {
            if !game.unarchivedGroups.isEmpty {
                Section {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(game.unarchivedGroups) { groupButton($0) }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                } header: {
                    Text("1 · Groups")
                }
            }

            Section {
                if game.unarchivedBoards.isEmpty {
                    Text(game.boards.isEmpty
                         ? "No saved cards yet. Add some from Add cards on the home screen."
                         : "All your cards are archived. Restore some from Add cards on the home screen.")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 6)], spacing: 6) {
                        ForEach(game.unarchivedBoards) { cardButton($0) }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Cards to play (\(picked.count) of \(game.unarchivedBoards.count))")
            } footer: {
                Text("Pick a group, or tap single cards to add or take them out.")
            }

            Section {
                ForEach(ruleChoices) { pattern in
                    Button { ruleID = pattern.id } label: {
                        HStack(spacing: 12) {
                            PatternThumbnail(rule: pattern.rule).frame(width: 34)
                            Text(pattern.name).foregroundStyle(.primary)
                            if library.isFavorite(pattern.id) {
                                Image(systemName: "star.fill")
                                    .font(.caption)
                                    .foregroundStyle(.yellow)
                                    .accessibilityLabel("Favorite")
                            }
                            Spacer()
                            if pattern.id == ruleID {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .accessibilityAddTraits(pattern.id == ruleID ? .isSelected : [])
                }
                Button("Choose from Patterns…", systemImage: "square.grid.2x2") { showingPatterns = true }
                Button("New rule…", systemImage: "plus.circle") { showingNewRule = true }
                Toggle("Free center square", isOn: $freeCenter)
            } header: {
                Text("2 · Winning rule")
            } footer: {
                Text("Five in a row is picked for each new game. Star patterns in Patterns to list them here.")
            }

            Section {
                Button {
                    store.startGame(boardIDs: picked, rule: chosenRule, freeCenter: freeCenter)
                    onStart()
                } label: {
                    Text(picked.isEmpty ? "Pick at least one card" : "Start game with \(picked.count) card\(picked.count == 1 ? "" : "s")")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(picked.isEmpty)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text("The screen stays awake only while you're on the play screen.")
            }
        }
        .navigationTitle("New game")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showingPatterns) {
            PatternsView(currentID: ruleID) { pattern in
                choose(pattern.id)
                showingPatterns = false
            }
        }
        .sheet(isPresented: $showingNewRule) {
            RuleSetupView(mode: .pattern(title: "New rule", initial: .fiveInARow) { rule in
                if let existing = library.pattern(named: rule.name), existing.rule != rule { return false }
                let saved = store.savedPatterns.save(rule)
                choose(saved.id)
                return true
            })
        }
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            // Start from the cards picked last time; the rule always starts as Five in a row.
            picked = game.activeBoardIDs
            freeCenter = game.freeCenter
        }
    }

    private func choose(_ id: UUID) {
        ruleID = id
        if !ruleChoices.contains(where: { $0.id == id }) { extraRuleIDs.append(id) }
    }

    private func groupButton(_ group: BoardGroup) -> some View {
        let ids = game.boards(in: group).map(\.id)
        let isOn = !ids.isEmpty && ids.allSatisfy(picked.contains)
        let needsReview = store.boardsNeedingReview(in: group).count
        return Button {
            if isOn {
                picked.removeAll { ids.contains($0) }
            } else {
                for id in ids where !picked.contains(id) { picked.append(id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.headline).lineLimit(1)
                Text(isOn ? "Playing all \(ids.count)" : "\(ids.count) card\(ids.count == 1 ? "" : "s")")
                    .font(.footnote)
                    .opacity(0.85)
                if needsReview > 0 {
                    Label(needsReview == 1 ? "1 card needs review" : "\(needsReview) cards need review",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isOn ? Color.yellow : Color.warning)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(isOn ? Color.accentColor : Color(.secondarySystemGroupedBackground)))
            .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .disabled(ids.isEmpty)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func cardButton(_ board: BingoBoard) -> some View {
        let isOn = picked.contains(board.id)
        let needsReview = store.reviewCount(for: board) > 0
        return Button {
            if isOn { picked.removeAll { $0 == board.id } } else { picked.append(board.id) }
        } label: {
            HStack(spacing: 4) {
                Text(board.name).lineLimit(1).minimumScaleFactor(0.8)
                if needsReview {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(isOn ? Color.yellow : Color.warning)
                        .accessibilityLabel("Needs review")
                }
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 9).fill(isOn ? Color.accentColor : Color(.tertiarySystemFill)))
            .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
