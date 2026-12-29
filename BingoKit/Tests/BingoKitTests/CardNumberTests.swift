import Foundation
import Testing
@testable import BingoKit

@Suite("Card numbers")
struct CardNumberTests {
    @Test func savedWithTheCardAndMissingFromOldSaves() throws {
        let game = BingoGame(boards: [BingoBoard(name: "Board 1", cardNumber: "68478")])
        let data = try JSONEncoder().encode(game)
        #expect(try JSONDecoder().decode(BingoGame.self, from: data) == game)

        var old = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var boards = try #require(old["boards"] as? [[String: Any]])
        #expect(boards[0].removeValue(forKey: "cardNumber") != nil)
        old["boards"] = boards
        let loaded = try JSONDecoder().decode(BingoGame.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(loaded.boards[0].name == "Board 1")
        #expect(loaded.boards[0].cardNumber == nil)
    }

    @Test func trimmedAndEmptyMeansNone() {
        var board = BingoBoard(name: "A", cardNumber: " 00123 ")
        #expect(board.cardNumber == "00123")
        board.setCardNumber("  ")
        #expect(board.cardNumber == nil)
    }

    @Test func clearingTheCardForgetsIt() {
        var board = BingoBoard(name: "A", cardNumber: "68478")
        board.clear()
        #expect(board.cardNumber == nil)
    }

    @Test func keptInPastGames() throws {
        var numbers: [Int?] = Array(repeating: nil, count: 25)
        numbers[0] = 1
        var game = BingoGame(boards: [BingoBoard(name: "A", numbers: numbers, cardNumber: "68478")])
        game.call(1)
        let past = try #require(PastGame(finishing: game))
        let reloaded = try JSONDecoder().decode(PastGame.self, from: JSONEncoder().encode(past))
        #expect(reloaded.boards[0].cardNumber == "68478")
    }

    @Test func savingASheetKeepsEachCardsNumber() {
        var game = BingoGame()
        let first: [Int?] = [1] + Array(repeating: nil, count: 24)
        let second: [Int?] = [2] + Array(repeating: nil, count: 24)
        game.addGroupedBoards([[first, second]], cardNumbers: [["68478", nil]])
        #expect(game.boards.map(\.cardNumber) == ["68478", nil])
    }
}
