import Foundation
import Testing
@testable import BingoKit

@Suite("Archived boards")
struct ArchivedBoardTests {
    let a = BingoBoard(name: "A")
    let b = BingoBoard(name: "B")
    let c = BingoBoard(name: "C")

    private func makeGame() -> BingoGame {
        BingoGame(boards: [a, b, c],
                  groups: [BoardGroup(name: "AB", boardIDs: [a.id, b.id]), BoardGroup(name: "New")],
                  activeBoardIDs: [a.id, c.id])
    }

    @Test func archivingHidesABoardAndTakesItOutOfPlay() {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id])
        #expect(game.boards.count == 3)
        #expect(game.unarchivedBoards == [b, c])
        #expect(game.archivedBoards == [a])
        #expect(game.inactiveBoards == [b])
        #expect(game.activeBoards == [c])
        #expect(game.boards(in: game.groups[0]) == [b])
    }

    @Test func restoringPutsABoardBackInItsGroupButNotInPlay() {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id])
        game.setArchived(false, boardIDs: [a.id])
        #expect(game.unarchivedBoards == [a, b, c])
        #expect(game.boards(in: game.groups[0]) == [a, b])
        #expect(game.activeBoardIDs == [c.id])
    }

    @Test func groupIsArchivedOnlyWhenAllItsBoardsAre() {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id])
        #expect(game.archivedGroups.isEmpty)
        game.setArchived(true, boardIDs: [b.id])
        #expect(game.archivedGroups.map(\.name) == ["AB"])
        // A group with no boards yet stays listed.
        #expect(game.unarchivedGroups.map(\.name) == ["New"])
        game.setArchived(false, boardIDs: [b.id])
        #expect(game.unarchivedGroups.map(\.name) == ["AB", "New"])
    }

    @Test func archivedBoardsCantBePutInPlay() {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id])
        game.setActive(true, boardID: a.id)
        #expect(!game.isActive(a.id))
        game.setActiveBoards([a.id, b.id])
        #expect(game.activeBoardIDs == [b.id])
        game.playGroup(id: game.groups[0].id)
        #expect(game.activeBoardIDs == [b.id])
        // All the group has left to play is playing.
        #expect(game.playState(of: game.groups[0]) == .playing)
    }

    @Test func defaultPlayListLeavesOutArchivedBoards() {
        #expect(BingoGame(boards: [a, b], archivedBoardIDs: [a.id]).activeBoardIDs == [b.id])
    }

    @Test func newNamesAndDuplicateChecksStillCountArchivedBoards() {
        let numbered = BingoBoard(name: "Board 7", numbers: [1] + Array(repeating: nil, count: 24))
        var game = BingoGame(boards: [numbered])
        game.setArchived(true, boardIDs: [numbered.id])
        #expect(game.nextBoardName() == "Board 8")
        #expect(game.board(withNumbers: numbered.numbers)?.id == numbered.id)
    }

    @Test func deletedAndUnknownBoardsAreForgotten() {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id, UUID()])
        #expect(game.archivedBoardIDs == [a.id])
        game.removeBoard(id: a.id)
        #expect(game.archivedBoardIDs.isEmpty)
    }

    @Test func archiveIsSavedAndOldSavesHaveNone() throws {
        var game = makeGame()
        game.setArchived(true, boardIDs: [a.id])
        let data = try JSONEncoder().encode(game)
        #expect(try JSONDecoder().decode(BingoGame.self, from: data) == game)

        var old = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["archivedBoardIDs"] = nil
        let loaded = try JSONDecoder().decode(BingoGame.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(loaded.archivedBoardIDs.isEmpty)
        #expect(loaded.unarchivedBoards == [a, b, c])
        #expect(loaded.activeBoardIDs == [c.id])
    }
}
