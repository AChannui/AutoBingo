import BingoKit
import SwiftUI

/// Screens reached from the home screen.
enum HomeRoute: Hashable {
    case newGame
    case cards
    case patterns
    case pastGames
}

/// The app's first screen: start or resume a game, add cards, manage patterns, and the last
/// few games. Playing opens full screen, and Pause comes back here.
struct HomeView: View {
    @Environment(GameStore.self) private var store
    /// Not `[HomeRoute]`: the screens pushed here also push their own routes (`BoardsRoute`,
    /// `PastGameRoute`), and a path of one type ignores links of any other.
    @State private var path = NavigationPath()
    @State private var showingPlay = false
    @State private var confirmingEnd = false

    private var game: BingoGame { store.game }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if store.gameInProgress { pausedCard } else { startCard }
                    HStack(spacing: 10) {
                        tile("Add cards", detail: "Scan a sheet of 6, one card, or type", systemImage: "camera") {
                            path.append(HomeRoute.cards)
                        }
                        tile("Patterns", detail: "Cruise library and your saved ones", systemImage: "square.grid.2x2") {
                            path.append(HomeRoute.patterns)
                        }
                    }
                    pastGames
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Cruise Bingo")
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .newGame:
                    NewGameView {
                        path = NavigationPath()
                        showingPlay = true
                    }
                case .cards: CardsView()
                case .patterns: PatternsView()
                case .pastGames: PastGamesView(embedded: true)
                }
            }
            .navigationDestination(for: PastGameRoute.self) { route in
                if let past = store.pastGames.game(id: route.id) { PastGameDetailView(game: past) }
            }
            .fullScreenCover(isPresented: $showingPlay) { PlayView() }
            .task {
                // Sample data only, so a saved game's rule is never changed.
                if DemoLaunch.pastGames != nil, let rule = DemoLaunch.rule { store.game.rule = rule }
                if DemoLaunch.pastGames != nil && DemoLaunch.screen == nil {
                    path.append(HomeRoute.pastGames)
                    if DemoLaunch.pastGames == "detail", let first = store.pastGames.games.first {
                        path.append(PastGameRoute(id: first.id))
                    }
                }
                if DemoLaunch.boardImage != nil || DemoLaunch.sheetImage != nil || !DemoLaunch.bulkBoardImages.isEmpty {
                    path = NavigationPath([HomeRoute.cards])
                }
                if DemoLaunch.callImage != nil { showingPlay = true }
                switch DemoLaunch.screen {
                case "play", "keypad": showingPlay = true
                case "newGame": path = NavigationPath([HomeRoute.newGame])
                case "cards": path = NavigationPath([HomeRoute.cards])
                case "archived":
                    // Sample data only, so saved cards are never put away.
                    if DemoLaunch.pastGames != nil, let group = game.groups.last {
                        store.game.setArchived(true, boardIDs: group.boardIDs)
                    }
                    path = NavigationPath([HomeRoute.cards])
                    path.append(BoardsRoute.archive)
                case "patterns": path = NavigationPath([HomeRoute.patterns])
                case "pastGames": path = NavigationPath([HomeRoute.pastGames])
                default: break
                }
            }
        }
    }

    private var summary: String {
        let cards = game.unarchivedBoards.count, groups = game.unarchivedGroups.count
        return "\(cards) saved card\(cards == 1 ? "" : "s") in \(groups) group\(groups == 1 ? "" : "s")"
    }

    private var startCard: some View {
        heroCard(eyebrow: "Next game") {
            Text("Ready when you are")
                .font(.title2.weight(.bold))
            Text("Pick your groups and the rule, then start calling.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
            heroButton("Start a game") { path.append(HomeRoute.newGame) }
        }
    }

    private var pausedCard: some View {
        heroCard(eyebrow: "Game paused") {
            Text("\(game.rule.name) · \(game.activeBoards.count) card\(game.activeBoards.count == 1 ? "" : "s")")
                .font(.title3.weight(.bold))
            Text(pausedDetail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
            heroButton("Resume game") { showingPlay = true }
            Button("End this game") { confirmingEnd = true }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 36)
                .confirmationDialog("End this game?", isPresented: $confirmingEnd, titleVisibility: .visible) {
                    Button("End game", role: .destructive) { store.endGame() }
                } message: {
                    Text(PastGame(finishing: game) != nil
                         ? "It's saved to Past games with its \(game.calls.count) called numbers."
                         : "Nothing has been called yet, so there's nothing to save.")
                }
        }
    }

    private var pausedDetail: String {
        var parts = ["\(game.calls.count) called"]
        if let last = game.lastCall { parts.append("last \(BingoColumn.label(for: last))") }
        if let best = game.activeBoards.min(by: { game.progress(for: $0).cellsAway < game.progress(for: $1).cellsAway }) {
            let progress = game.progress(for: best)
            parts.append(progress.isWinner ? "\(best.name) has BINGO" : "\(best.name) \(progress.cellsAway) to go")
        }
        return parts.joined(separator: " · ")
    }

    private func heroCard(eyebrow: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.75))
            content()
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(red: 0.04, green: 0.16, blue: 0.29)))
    }

    private func heroButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.96, green: 0.72, blue: 0.0)))
                .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func tile(_ title: String, detail: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                Text(title).font(.headline)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var pastGames: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Past games").font(.title3.weight(.bold))
            Spacer()
            if !store.pastGames.games.isEmpty {
                Button("See all") { path.append(HomeRoute.pastGames) }
            }
        }
        .padding(.top, 8)
        if store.pastGames.games.isEmpty {
            Text("Games you finish are kept here, so you can look back at them.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(store.pastGames.games.prefix(3).enumerated()), id: \.element.id) { index, past in
                    if index > 0 { Divider().padding(.leading, 14) }
                    NavigationLink(value: PastGameRoute(id: past.id)) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(past.displayName()).font(.headline)
                                Text("\(past.startedAt.formatted(.dateTime.weekday(.abbreviated).hour().minute())) · \(past.rule.name) · \(past.boards.count) cards")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            PastGameResult(game: past).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
        }
    }
}

#Preview {
    HomeView()
        .environment(GameStore.preview)
}
