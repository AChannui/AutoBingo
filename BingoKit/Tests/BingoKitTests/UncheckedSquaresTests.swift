import Foundation
import Testing
@testable import BingoKit

@Suite("Unchecked squares")
struct UncheckedSquaresTests {
    private func fullBoard() -> BingoBoard {
        var board = BingoBoard(name: "Board 1")
        for cell in Cell.all where !cell.isCenter {
            board[cell] = cell.column * 15 + cell.row + 1
        }
        return board
    }

    @Test func surviveSavingAndLoading() throws {
        let squares = UncheckedSquares(cells: [UUID(): [Cell(0, 1), Cell(3, 4)], UUID(): [Cell(4, 0)]])
        let data = try JSONEncoder().encode(squares)
        #expect(try JSONDecoder().decode(UncheckedSquares.self, from: data) == squares)
    }

    @Test func pruningDropsDeletedBoardsAndCheckedOnes() {
        let kept = UUID(), deleted = UUID(), checked = UUID()
        let squares = UncheckedSquares(cells: [kept: [Cell(0, 1)], deleted: [Cell(1, 1)], checked: []])
        #expect(squares.pruned(to: [kept, checked]).cells == [kept: [Cell(0, 1)]])
    }

    @Test func reviewCountsEachSquareOnce() {
        var board = fullBoard()
        #expect(board.squaresToReview(unchecked: []).isEmpty)
        board[Cell(0, 1)] = nil
        // (0,1) is both missing and unchecked; (3,4) is only unchecked.
        #expect(board.squaresToReview(unchecked: [Cell(0, 1), Cell(3, 4)]) == [Cell(0, 1), Cell(3, 4)])
    }
}
