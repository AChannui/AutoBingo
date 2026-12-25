import Foundation

/// A finished game, kept so it can be looked back on, named and given notes.
///
/// The boards are full copies of the ones in play at the end, so editing or deleting a saved
/// board later doesn't change history. As in `BingoGame`, marks and wins are never stored:
/// they're worked out from the boards, the calls and the rule.
public struct PastGame: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    /// What the person called it; `nil` until they name it. Show `displayName(calendar:)`.
    public fileprivate(set) var name: String?
    public fileprivate(set) var notes: String
    /// When the first number was called.
    public let startedAt: Date
    public let endedAt: Date
    /// The boards in play when the game ended, in play order.
    public let boards: [BingoBoard]
    /// Names of the groups whose boards were all in play.
    public let groupNames: [String]
    public let calls: [Int]
    public let freeCenter: Bool
    /// The rule when the game ended.
    public let rule: WinningRule
    /// Boards whose bingo the person said they claimed. Nothing fills this in yet.
    public var claimedBoardIDs: [UUID]

    public init(
        id: UUID = UUID(),
        name: String? = nil,
        notes: String = "",
        startedAt: Date,
        endedAt: Date,
        boards: [BingoBoard],
        groupNames: [String] = [],
        calls: [Int],
        freeCenter: Bool = true,
        rule: WinningRule,
        claimedBoardIDs: [UUID] = []
    ) {
        self.id = id
        self.name = Self.cleaned(name)
        self.notes = notes
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.boards = boards
        self.groupNames = groupNames
        self.calls = calls
        self.freeCenter = freeCenter
        self.rule = rule
        self.claimedBoardIDs = claimedBoardIDs
    }

    /// Records a game as it stands. Returns `nil` when there's nothing worth keeping: no numbers
    /// called, or no filled-in board in play.
    public init?(finishing game: BingoGame, at date: Date = Date()) {
        let boards = game.activeBoards.filter { !$0.isEmpty }
        guard !game.calls.isEmpty, !boards.isEmpty else { return nil }
        self.init(
            // A game already under way before start times were saved has none, so use the end.
            startedAt: min(game.startedAt ?? date, date),
            endedAt: date,
            boards: boards,
            groupNames: game.groups.filter {
                [.playing, .playingWithOthers].contains(game.playState(of: $0))
            }.map(\.name),
            calls: game.calls,
            freeCenter: game.freeCenter,
            rule: game.rule
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, notes, startedAt, endedAt, boards, groupNames, calls, freeCenter, rule, claimedBoardIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decodeIfPresent(String.self, forKey: .name),
            notes: try container.decodeIfPresent(String.self, forKey: .notes) ?? "",
            startedAt: try container.decode(Date.self, forKey: .startedAt),
            endedAt: try container.decode(Date.self, forKey: .endedAt),
            boards: try container.decode([BingoBoard].self, forKey: .boards),
            groupNames: try container.decodeIfPresent([String].self, forKey: .groupNames) ?? [],
            calls: try container.decode([Int].self, forKey: .calls),
            freeCenter: try container.decode(Bool.self, forKey: .freeCenter),
            rule: try container.decode(WinningRule.self, forKey: .rule),
            claimedBoardIDs: try container.decodeIfPresent([UUID].self, forKey: .claimedBoardIDs) ?? []
        )
    }

    /// The person's name for the game, or one from the time of day, like "Afternoon bingo".
    public func displayName(calendar: Calendar = .current) -> String {
        name ?? defaultName(calendar: calendar)
    }

    public func defaultName(calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: startedAt) {
        case 5..<12: "Morning bingo"
        case 12..<17: "Afternoon bingo"
        case 17..<22: "Evening bingo"
        default: "Late night bingo"
        }
    }

    public func markedCells(on board: BingoBoard) -> Set<Cell> {
        BingoEngine.markedCells(on: board, called: Set(calls), freeCenter: freeCenter)
    }

    public func progress(for board: BingoBoard) -> RuleProgress {
        BingoEngine.evaluate(rule, marked: markedCells(on: board))
    }

    public var winningBoards: [BingoBoard] {
        boards.filter { progress(for: $0).isWinner }
    }

    /// How many numbers the closest board still needed (0 when a board won).
    public var closestCellsAway: Int {
        boards.map { progress(for: $0).cellsAway }.min() ?? 0
    }

    /// Trimmed, or `nil` if there's nothing left.
    fileprivate static func cleaned(_ name: String?) -> String? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Every finished game, newest first. Pure logic for the app's store, kept here so it can be tested.
public struct PastGameList: Codable, Hashable, Sendable {
    public private(set) var games: [PastGame]

    public init(games: [PastGame] = []) {
        self.games = games.sorted { $0.endedAt > $1.endedAt }
    }

    public func game(id: UUID) -> PastGame? {
        games.first { $0.id == id }
    }

    public mutating func add(_ game: PastGame) {
        let index = games.firstIndex { $0.endedAt <= game.endedAt } ?? games.endIndex
        games.insert(game, at: index)
    }

    /// Names a game. An empty name goes back to the default one. Two games may share a name.
    public mutating func rename(id: UUID, to name: String) {
        guard let index = games.firstIndex(where: { $0.id == id }) else { return }
        games[index].name = PastGame.cleaned(name)
    }

    public mutating func setNotes(id: UUID, to notes: String) {
        guard let index = games.firstIndex(where: { $0.id == id }) else { return }
        games[index].notes = notes
    }

    public mutating func remove(id: UUID) {
        games.removeAll { $0.id == id }
    }
}
