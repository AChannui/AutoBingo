import BingoKit
import SwiftUI

/// Opens one past game from a list.
struct PastGameRoute: Hashable {
    let id: UUID
}

/// Every finished game, newest first and grouped by day. Tap one to name it, add notes and see
/// how it went. `embedded` shows it inside the home screen's navigation instead of as a sheet.
struct PastGamesView: View {
    var embedded = false
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var path: [PastGameRoute] = []

    var body: some View {
        if embedded {
            list
        } else {
            NavigationStack(path: $path) {
                list
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
                    .task {
                        if DemoLaunch.pastGames == "detail", let first = store.pastGames.games.first {
                            path = [PastGameRoute(id: first.id)]
                        }
                    }
            }
        }
    }

    /// Games grouped by the day they started, newest day first.
    private var days: [(day: Date, games: [PastGame])] {
        let calendar = Calendar.current
        var result: [(day: Date, games: [PastGame])] = []
        for game in store.pastGames.games {
            let day = calendar.startOfDay(for: game.startedAt)
            if let index = result.firstIndex(where: { $0.day == day }) {
                result[index].games.append(game)
            } else {
                result.append((day, [game]))
            }
        }
        return result
    }

    private var list: some View {
            List {
                ForEach(days, id: \.day) { day in
                    Section(day.day.formatted(.dateTime.weekday(.wide).month().day())) {
                        ForEach(day.games) { game in
                            NavigationLink(value: PastGameRoute(id: game.id)) { row(game) }
                                .swipeActions {
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        store.pastGames.remove(id: game.id)
                                    }
                                }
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
            .navigationDestination(for: PastGameRoute.self) { route in
                if let game = store.pastGames.game(id: route.id) {
                    PastGameDetailView(game: game)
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
                        Text("\(game.startedAt.formatted(date: .omitted, time: .shortened)) · \(game.rule.name) · \(game.boards.count) card\(game.boards.count == 1 ? "" : "s")")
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
