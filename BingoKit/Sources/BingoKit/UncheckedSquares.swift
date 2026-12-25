import Foundation

/// Squares the scanner wasn't sure about and the person hasn't checked yet, per board. Saved to
/// the phone, so a card that needs a look still says so after the app is closed and reopened.
public struct UncheckedSquares: Codable, Hashable, Sendable {
    public var cells: [UUID: Set<Cell>]

    public init(cells: [UUID: Set<Cell>] = [:]) {
        self.cells = cells
    }

    /// Only the entries that still matter: boards that exist, with at least one square to check.
    public func pruned(to boardIDs: some Sequence<UUID>) -> UncheckedSquares {
        let known = Set(boardIDs)
        return UncheckedSquares(cells: cells.filter { known.contains($0.key) && !$0.value.isEmpty })
    }
}

extension BingoBoard {
    /// Every square to look at before playing: the ones with a problem (missing, out of column or
    /// repeated numbers) and the unchecked ones. A square with both counts once.
    public func squaresToReview(unchecked: Set<Cell>) -> Set<Cell> {
        unchecked.union(issues.flatMap(\.cells))
    }
}
