import Foundation

/// Everything about the game in progress: every saved board, how they're grouped, which of them
/// are in play, the calls so far and the rules.
/// Marks are never stored — they're derived from `calls`, so undo is always safe, and a board
/// switched into play mid-game picks up every number already called.
public struct BingoGame: Codable, Hashable, Sendable {
    /// All saved boards, whether or not they're being played right now.
    public var boards: [BingoBoard] {
        didSet { forgetDeletedBoards() }
    }
    /// Named sets of saved boards, for putting several into play at once.
    public var groups: [BoardGroup] {
        didSet { forgetDeletedBoards() }
    }
    /// The boards in play, in the order they were switched on. Only these are marked and checked for wins.
    public private(set) var activeBoardIDs: [UUID]
    /// Saved boards put away: kept with their numbers and groups, but left out of groups and of
    /// picking boards to play until they're restored. An archived board is never in play.
    public private(set) var archivedBoardIDs: Set<UUID>
    public private(set) var calls: [Int] {
        didSet {
            if calls.isEmpty { startedAt = nil } else if startedAt == nil { startedAt = Date() }
        }
    }
    /// When the first number was called; `nil` until then.
    public private(set) var startedAt: Date?
    public var freeCenter: Bool
    public var rule: WinningRule

    /// - Parameter activeBoardIDs: which boards are in play; `nil` means all of them.
    public init(
        boards: [BingoBoard] = [],
        groups: [BoardGroup] = [],
        activeBoardIDs: [UUID]? = nil,
        archivedBoardIDs: Set<UUID> = [],
        calls: [Int] = [],
        startedAt: Date? = nil,
        freeCenter: Bool = true,
        rule: WinningRule = .fiveInARow
    ) {
        self.boards = boards
        self.groups = groups
        self.activeBoardIDs = (activeBoardIDs ?? boards.map(\.id)).filter { !archivedBoardIDs.contains($0) }
        self.archivedBoardIDs = archivedBoardIDs
        self.calls = calls
        self.startedAt = startedAt
        self.freeCenter = freeCenter
        self.rule = rule
        forgetDeletedBoards()
    }

    private enum CodingKeys: String, CodingKey {
        case boards, groups, activeBoardIDs, archivedBoardIDs, calls, startedAt, freeCenter, rule
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let boards = try container.decode([BingoBoard].self, forKey: .boards)
        self.init(
            boards: boards,
            groups: try container.decodeIfPresent([BoardGroup].self, forKey: .groups) ?? [],
            // Games saved before boards could be switched on and off had every board in play.
            activeBoardIDs: try container.decodeIfPresent([UUID].self, forKey: .activeBoardIDs),
            // Games saved before boards could be archived have none put away.
            archivedBoardIDs: try container.decodeIfPresent(Set<UUID>.self, forKey: .archivedBoardIDs) ?? [],
            calls: try container.decode([Int].self, forKey: .calls),
            // Games saved before past games were kept have no start time.
            startedAt: try container.decodeIfPresent(Date.self, forKey: .startedAt),
            freeCenter: try container.decode(Bool.self, forKey: .freeCenter),
            rule: try container.decode(WinningRule.self, forKey: .rule)
        )
    }

    public enum CallResult: Equatable, Sendable {
        case added
        case duplicate
        case invalid
        /// A real bingo number, but in a column this game's rule never uses.
        case notAllowed
    }

    /// The columns numbers can be called from under this game's rule.
    public var callableColumns: Set<BingoColumn> { rule.callableColumns(freeCenter: freeCenter) }

    /// Whether this number's column can be called in this game. False for anything outside 1–75.
    public func isCallable(_ number: Int) -> Bool {
        BingoColumn(number: number).map(callableColumns.contains) ?? false
    }

    public var calledNumbers: Set<Int> { Set(calls) }
    public var lastCall: Int? { calls.last }

    @discardableResult
    public mutating func call(_ number: Int) -> CallResult {
        guard BingoColumn.validNumbers.contains(number) else { return .invalid }
        guard !calls.contains(number) else { return .duplicate }
        guard isCallable(number) else { return .notAllowed }
        calls.append(number)
        return .added
    }

    @discardableResult
    public mutating func undoLastCall() -> Int? {
        calls.popLast()
    }

    public mutating func removeCall(_ number: Int) {
        calls.removeAll { $0 == number }
    }

    /// Makes the called numbers exactly `numbers` — used when a photo of the caller's board,
    /// which shows every call so far, is the source of truth.
    ///
    /// The photo doesn't say what order numbers were called in, so calls already made keep
    /// their order and new ones follow, lowest first — except `latest`, which goes last
    /// (if it's one of `numbers`). Invalid numbers are ignored.
    public mutating func replaceCalls(with numbers: Set<Int>, latest: Int? = nil) {
        let valid = numbers.filter { BingoColumn.validNumbers.contains($0) }
        let latest = latest.flatMap { valid.contains($0) ? $0 : nil }
        var result = calls.filter { valid.contains($0) && $0 != latest }
        let kept = Set(result)
        result += valid.filter { !kept.contains($0) && $0 != latest }.sorted()
        if let latest { result.append(latest) }
        calls = result
    }

    /// Clears the calls. Rules, free-center setting and saved boards carry over; the boards
    /// in play optionally do too (otherwise everything is put aside, ready to pick again).
    public mutating func startNewGame(keepActiveBoards: Bool) {
        calls.removeAll()
        if !keepActiveBoards { activeBoardIDs.removeAll() }
    }

    // MARK: Saved and active boards

    /// The boards in play, in the order they were switched on.
    public var activeBoards: [BingoBoard] {
        let byID = Dictionary(uniqueKeysWithValues: boards.map { ($0.id, $0) })
        return activeBoardIDs.compactMap { byID[$0] }
    }

    /// Saved boards that aren't in play or archived, in the order they were saved.
    public var inactiveBoards: [BingoBoard] {
        let active = Set(activeBoardIDs)
        return unarchivedBoards.filter { !active.contains($0.id) }
    }

    public func isActive(_ boardID: UUID) -> Bool {
        activeBoardIDs.contains(boardID)
    }

    /// Puts a saved board into play (added after the ones already in play), or takes it out.
    public mutating func setActive(_ active: Bool, boardID: UUID) {
        if active {
            guard boards.contains(where: { $0.id == boardID }), !isArchived(boardID), !isActive(boardID) else { return }
            activeBoardIDs.append(boardID)
        } else {
            activeBoardIDs.removeAll { $0 == boardID }
        }
    }

    /// Makes exactly these boards the ones in play, in this order. Archived boards are skipped.
    public mutating func setActiveBoards(_ boardIDs: [UUID]) {
        var seen = Set<UUID>()
        activeBoardIDs = boardIDs.filter { !isArchived($0) && seen.insert($0).inserted }
        forgetDeletedBoards()
    }

    /// Saves a new board; it goes into play only if asked.
    public mutating func addBoard(_ board: BingoBoard, active: Bool = false) {
        boards.append(board)
        if active { setActive(true, boardID: board.id) }
    }

    public mutating func removeBoard(id: UUID) {
        boards.removeAll { $0.id == id }
    }

    /// The saved board with exactly these numbers, if this card was already added.
    /// An empty card never matches.
    public func board(withNumbers numbers: [Int?]) -> BingoBoard? {
        guard numbers.contains(where: { $0 != nil }) else { return nil }
        return boards.first { $0.numbers == numbers }
    }

    /// "Board N", one past the highest such number already used, so names stay unique.
    public func nextBoardName() -> String {
        let used = boards.compactMap { board -> Int? in
            guard board.name.hasPrefix("Board ") else { return nil }
            return Int(board.name.dropFirst("Board ".count))
        }
        return "Board \((used.max() ?? 0) + 1)"
    }

    // MARK: Archived boards

    /// Saved boards that can be picked for a game, in the order they were saved.
    public var unarchivedBoards: [BingoBoard] {
        boards.filter { !isArchived($0.id) }
    }

    public var archivedBoards: [BingoBoard] {
        boards.filter { isArchived($0.id) }
    }

    public func isArchived(_ boardID: UUID) -> Bool {
        archivedBoardIDs.contains(boardID)
    }

    /// Puts saved boards away, taking them out of play, or brings them back (not in play).
    /// They stay in their groups either way, so restoring one puts it back where it was.
    public mutating func setArchived(_ archived: Bool, boardIDs: some Sequence<UUID>) {
        if archived {
            archivedBoardIDs.formUnion(Set(boardIDs).intersection(boards.map(\.id)))
            activeBoardIDs.removeAll(where: isArchived)
        } else {
            archivedBoardIDs.subtract(boardIDs)
        }
    }

    /// Whether every board in the group is archived, which hides the group too. A group with no
    /// boards isn't archived: it's one that's still being filled.
    public func isArchived(_ group: BoardGroup) -> Bool {
        !group.boardIDs.isEmpty && group.boardIDs.allSatisfy(isArchived)
    }

    /// Groups with something to play, plus empty ones.
    public var unarchivedGroups: [BoardGroup] {
        groups.filter { !isArchived($0) }
    }

    public var archivedGroups: [BoardGroup] {
        groups.filter { isArchived($0) }
    }

    // MARK: Groups

    /// Saves a new group and returns its ID. Board IDs that aren't saved boards are ignored.
    @discardableResult
    public mutating func addGroup(name: String, boardIDs: [UUID] = []) -> UUID {
        let group = BoardGroup(name: name, boardIDs: boardIDs)
        groups.append(group)
        return group.id
    }

    /// Saves several sets of cards, each set as a new group with default names ("Board N",
    /// "Group N"). Empty sets are skipped. The boards are saved but not in play.
    /// `cardNumbers`, if given, holds each card's printed number, arranged like `sets`.
    /// Returns each card's new board ID, in the same arrangement as `sets`.
    @discardableResult
    public mutating func addGroupedBoards(_ sets: [[[Int?]]], cardNumbers: [[String?]]? = nil) -> [[UUID]] {
        sets.enumerated().map { setIndex, cards in
            guard !cards.isEmpty else { return [] }
            let ids = cards.enumerated().map { index, numbers in
                let board = BingoBoard(name: nextBoardName(), numbers: numbers, cardNumber: cardNumbers?[setIndex][index])
                addBoard(board)
                return board.id
            }
            addGroup(name: nextGroupName(), boardIDs: ids)
            return ids
        }
    }

    public mutating func removeGroup(id: UUID) {
        groups.removeAll { $0.id == id }
    }

    public mutating func removeGroups(ids: Set<UUID>) {
        groups.removeAll { ids.contains($0.id) }
    }

    public func group(id: UUID) -> BoardGroup? {
        groups.first { $0.id == id }
    }

    /// The group's boards, in group order, skipping any that were deleted or archived.
    public func boards(in group: BoardGroup) -> [BingoBoard] {
        let byID = Dictionary(uniqueKeysWithValues: unarchivedBoards.map { ($0.id, $0) })
        return group.boardIDs.compactMap { byID[$0] }
    }

    /// Groups this board belongs to.
    public func groups(containing boardID: UUID) -> [BoardGroup] {
        groups.filter { $0.contains(boardID) }
    }

    public mutating func setBoard(_ boardID: UUID, inGroup groupID: UUID, _ included: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        if included {
            guard boards.contains(where: { $0.id == boardID }), !groups[index].contains(boardID) else { return }
            groups[index].boardIDs.append(boardID)
        } else {
            groups[index].boardIDs.removeAll { $0 == boardID }
        }
    }

    /// Puts a group's boards into play. Replacing takes every other board out of play;
    /// otherwise the group's boards are added after the ones already playing.
    public mutating func playGroup(id: UUID, replacingActive: Bool = true) {
        guard let group = group(id: id) else { return }
        setActiveBoards((replacingActive ? [] : activeBoardIDs) + group.boardIDs)
    }

    /// Takes a group's boards out of play, leaving any others playing.
    public mutating func stopPlayingGroup(id: UUID) {
        guard let group = group(id: id) else { return }
        activeBoardIDs.removeAll { group.contains($0) }
    }

    public enum GroupPlayState: Equatable, Sendable {
        /// None of the group's boards are playing (or the group is empty).
        case notPlaying
        /// Some of its boards are playing.
        case partlyPlaying
        /// All of its boards are playing, along with others.
        case playingWithOthers
        /// Exactly this group's boards are playing.
        case playing
    }

    /// Archived boards don't count: a group is fully playing when all it has left to play is.
    public func playState(of group: BoardGroup) -> GroupPlayState {
        let members = Set(group.boardIDs).subtracting(archivedBoardIDs)
        let active = Set(activeBoardIDs)
        let playingMembers = members.intersection(active)
        if members.isEmpty || playingMembers.isEmpty { return .notPlaying }
        if playingMembers.count < members.count { return .partlyPlaying }
        return active == members ? .playing : .playingWithOthers
    }

    /// "Group N", one past the highest such number already used.
    public func nextGroupName() -> String {
        let used = groups.compactMap { group -> Int? in
            guard group.name.hasPrefix("Group ") else { return nil }
            return Int(group.name.dropFirst("Group ".count))
        }
        return "Group \((used.max() ?? 0) + 1)"
    }

    /// Drops deleted boards from the play list, the archive and every group.
    private mutating func forgetDeletedBoards() {
        let saved = Set(boards.map(\.id))
        if !archivedBoardIDs.isSubset(of: saved) { archivedBoardIDs.formIntersection(saved) }
        if activeBoardIDs.contains(where: { !saved.contains($0) }) {
            activeBoardIDs.removeAll { !saved.contains($0) }
        }
        for index in groups.indices where groups[index].boardIDs.contains(where: { !saved.contains($0) }) {
            groups[index].boardIDs.removeAll { !saved.contains($0) }
        }
    }

    // MARK: Marking and winning

    public func markedCells(on board: BingoBoard) -> Set<Cell> {
        BingoEngine.markedCells(on: board, called: calledNumbers, freeCenter: freeCenter)
    }

    public func progress(for board: BingoBoard) -> RuleProgress {
        BingoEngine.evaluate(rule, marked: markedCells(on: board))
    }

    /// Boards in play that have won.
    public var winningBoards: [BingoBoard] {
        activeBoards.filter { progress(for: $0).isWinner }
    }

    /// Boards in play that are one number from winning now but weren't with these earlier calls,
    /// so the app can buzz once as a board gets close and not again on every call after.
    public func boardsNewlyOneAway(since earlierCalls: [Int]) -> [BingoBoard] {
        let earlier = Set(earlierCalls)
        return activeBoards.filter { board in
            let before = BingoEngine.evaluate(rule, board: board, called: earlier, freeCenter: freeCenter)
            return progress(for: board).isOneAway && !before.isOneAway && !before.isWinner
        }
    }

    /// Boards in play that have this number somewhere on them.
    public func boards(containing number: Int) -> [BingoBoard] {
        activeBoards.filter { !$0.cells(containing: number).isEmpty }
    }

    /// Boards in play that have this number on a square the winning rule can use. A number on any
    /// other square is left blank during play, so it doesn't count as a hit.
    public func boardsHit(by number: Int) -> [BingoBoard] {
        let usable = rule.usableCells
        return activeBoards.filter { $0.cells(containing: number).contains(where: usable.contains) }
    }
}
