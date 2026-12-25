import BingoKit
import SwiftUI

/// Every finished game, newest first. Tap one to name it, add notes and see how it went.
struct PastGamesView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.pastGames.games) { game in
                    NavigationLink(value: game.id) { row(game) }
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.pastGames.remove(id: game.id)
                            }
                        }
                }
            }
            .overlay {
                if store.pastGames.games.isEmpty {
                    ContentUnavailableView(
                        "No past games yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("When you start a new game, the one you finished is kept here.")
                    )
                }
            }
            .navigationTitle("Past games")
            .navigationDestination(for: UUID.self) { id in
                if let game = store.pastGames.game(id: id) {
                    PastGameDetailView(game: game)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                if DemoLaunch.pastGames == "detail", let first = store.pastGames.games.first { path = [first.id] }
            }
        }
    }

    private func row(_ game: PastGame) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(game.displayName())
                    .font(.headline)
                Spacer()
                PastGameResult(game: game)
                    .font(.subheadline)
            }
            Text("\(game.startedAt.formatted(date: .abbreviated, time: .shortened)) · \(game.rule.name)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !game.notes.isEmpty {
                Text(game.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

/// "Bingo" or how close the best board came.
struct PastGameResult: View {
    let game: PastGame

    var body: some View {
        if game.winningBoards.isEmpty {
            Text("\(game.closestCellsAway) away")
                .foregroundStyle(.secondary)
        } else {
            // Not a Label: in a list row, that stretches the row and shortens its divider.
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .accessibilityHidden(true)
                Text("Bingo")
            }
            .foregroundStyle(.success)
        }
    }
}

#Preview {
    PastGamesView()
        .environment(GameStore.preview)
}
