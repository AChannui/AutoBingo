import Foundation
import Testing
@testable import BingoKit

@Suite("Past games")
struct PastGameTests {
    let a = sampleBoard(name: "A"), b = sampleBoard(name: "B"), c = sampleBoard(name: "C")

    private func past(endedAt seconds: TimeInterval, name: String? = nil) -> PastGame {
        PastGame(name: name, startedAt: Date(timeIntervalSince1970: seconds - 60),
                 endedAt: Date(timeIntervalSince1970: seconds), boards: [a], calls: [5], rule: .fiveInARow)
    }

    @Test func recordsTheBoardsInPlayAndTheirGroups() throws {
        var game = BingoGame(boards: [a, b, c], activeBoardIDs: [b.id, a.id], freeCenter: false)
        game.addGroup(name: "Sheet 1 left", boardIDs: [a.id, b.id])
        game.addGroup(name: "Half playing", boardIDs: [a.id, c.id])
        game.addGroup(name: "Empty")
        for n in [1, 16, 31, 46, 61] { game.call(n) }  // top row
        let record = try #require(PastGame(finishing: game))
        #expect(record.boards.map(\.name) == ["B", "A"])
        #expect(record.groupNames == ["Sheet 1 left"])
        #expect(record.calls == [1, 16, 31, 46, 61])
        #expect(!record.freeCenter)
        #expect(record.startedAt == game.startedAt)
        #expect(record.winningBoards.map(\.name) == ["B", "A"])
        #expect(record.closestCellsAway == 0)

        game.removeBoard(id: a.id)
        #expect(record.boards.count == 2, "Deleting a board doesn't change history")
    }

    @Test func nothingToRecordWithoutCallsOrBoards() {
        #expect(PastGame(finishing: BingoGame(boards: [a])) == nil)
        #expect(PastGame(finishing: BingoGame(boards: [a], activeBoardIDs: [], calls: [5])) == nil)
        #expect(PastGame(finishing: BingoGame(boards: [BingoBoard(name: "Blank")], calls: [5])) == nil)
    }

    @Test func gameStartsAtTheFirstCall() {
        var game = BingoGame(boards: [a])
        #expect(game.startedAt == nil)
        game.call(5)
        let start = game.startedAt
        #expect(start != nil)
        game.call(6)
        #expect(game.startedAt == start)
        game.undoLastCall(); game.undoLastCall()
        #expect(game.startedAt == nil, "Undoing the only call means it hasn't started")
        game.replaceCalls(with: [1, 2])
        #expect(game.startedAt != nil)
        game.startNewGame(keepActiveBoards: true)
        #expect(game.startedAt == nil)
    }

    @Test func gamesUnderWayBeforeStartTimesStillGetARecord() throws {
        let end = Date(timeIntervalSince1970: 1000)
        let record = try #require(PastGame(finishing: BingoGame(boards: [a], calls: [5]), at: end))
        #expect(record.startedAt == end)
    }

    @Test func namesAndNotes() {
        let game = past(endedAt: 100), other = past(endedAt: 50)
        var list = PastGameList(games: [other, game])
        list.rename(id: game.id, to: "  Mega jackpot night ")
        list.setNotes(id: game.id, to: "Won $50\nDeck 4")
        #expect(list.game(id: game.id)?.name == "Mega jackpot night")
        #expect(list.game(id: game.id)?.displayName() == "Mega jackpot night")
        #expect(list.game(id: game.id)?.notes == "Won $50\nDeck 4")
        #expect(list.game(id: other.id) == other)
        list.rename(id: game.id, to: "   ")
        #expect(list.game(id: game.id)?.name == nil, "Clearing the name brings back the default")
    }

    @Test func defaultNameComesFromTheTimeOfDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let names = [4, 5, 12, 17, 22].map { hour in
            past(endedAt: TimeInterval(hour * 3600 + 60)).displayName(calendar: calendar)
        }
        #expect(names == ["Late night bingo", "Morning bingo", "Afternoon bingo", "Evening bingo", "Late night bingo"])
    }

    @Test func newestFirstAndRemove() {
        var list = PastGameList(games: [past(endedAt: 1, name: "1"), past(endedAt: 3, name: "3")])
        list.add(past(endedAt: 4, name: "4"))
        list.add(past(endedAt: 2, name: "2"))
        #expect(list.games.compactMap(\.name) == ["4", "3", "2", "1"])
        list.remove(id: list.games[0].id)
        #expect(list.games.compactMap(\.name) == ["3", "2", "1"])
    }

    @Test func roundTripsThroughJSON() throws {
        var list = PastGameList(games: [past(endedAt: 100)])
        list.rename(id: list.games[0].id, to: "Night 1")
        list.setNotes(id: list.games[0].id, to: "Fun")
        let decoded = try JSONDecoder().decode(PastGameList.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
    }
}
