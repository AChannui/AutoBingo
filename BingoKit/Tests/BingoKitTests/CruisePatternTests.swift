import Foundation
import Testing
@testable import BingoKit

@Suite("Cruise pattern library")
struct CruisePatternTests {
    private func pattern(_ name: String) throws -> SavedPattern {
        try #require(SavedPattern.cruiseLibrary.first { $0.rule.name == name }, "Missing \(name)")
    }

    @Test func everyPatternCanBeWon() {
        for saved in SavedPattern.cruiseLibrary {
            let rule = saved.rule
            let total = rule.placements.count
            #expect(total > 0, "\(rule.name) has nothing to match")
            #expect(rule.occurrence.requiredCount(outOf: total) <= total, "\(rule.name) needs more than fit")
            // A fully called card wins every game.
            #expect(BingoEngine.evaluate(rule, marked: Set(Cell.all)).isWinner, "\(rule.name)")
        }
    }

    @Test func namesAndIDsAreUniqueAndStable() {
        let library = SavedPattern.cruiseLibrary
        #expect(Set(library.map(\.id)).count == library.count)
        #expect(Set(library.map(\.rule.name)).count == library.count)
        #expect(library == SavedPattern.cruiseLibrary, "Built-ins must not change between reads")
        #expect(SavedPattern.cruiseLibrarySections.map(\.title) == ["Lines", "Shapes", "Letters", "Full card"])
        #expect(library.count == SavedPattern.cruiseLibrarySections.map(\.patterns.count).reduce(0, +))
    }

    @Test func drawnShapesHaveTheRightSquares() throws {
        let expectedCounts = [
            "Four corners": 4, "Picture frame": 16, "Small picture frame": 8, "Letter X": 9,
            "Plus sign": 9, "Diamond": 8, "Kite": 7, "Layer cake": 15,
            "Letter L": 9, "Letter T": 9, "Letter U": 13, "Letter H": 13, "Letter E": 17,
            "Letter C": 13, "Letter N": 13, "Letter Z": 13,
        ]
        for (name, count) in expectedCounts {
            let placements = try pattern(name).rule.placements
            #expect(placements.count == 1, "\(name) is fixed in place")
            #expect(placements.first?.count == count, "\(name)")
        }
        #expect(try pattern("Letter X").rule.placements.first?.contains(.center) == true)
        #expect(try pattern("Picture frame").rule.placements.first?.contains(.center) == false)
    }

    @Test func postageStampNeedsACorner() throws {
        let rule = try pattern("Postage stamp").rule
        #expect(rule.placements.count == 4)
        let topRight: Set<Cell> = [Cell(0, 3), Cell(0, 4), Cell(1, 3), Cell(1, 4)]
        #expect(BingoEngine.evaluate(rule, marked: topRight).isWinner)
        let middle: Set<Cell> = [Cell(1, 1), Cell(1, 2), Cell(2, 1), Cell(2, 2)]
        #expect(!BingoEngine.evaluate(rule, marked: middle).isWinner)

        let two = try pattern("Two postage stamps").rule
        #expect(!BingoEngine.evaluate(two, marked: topRight).isWinner)
        let bottomLeft: Set<Cell> = [Cell(3, 0), Cell(3, 1), Cell(4, 0), Cell(4, 1)]
        #expect(BingoEngine.evaluate(two, marked: topRight.union(bottomLeft)).isWinner)
    }

    @Test func letterLOnlyCountsAsDrawnButCrazyLTurns() throws {
        // An L turned upside down: top row plus the O column.
        let turned = Set((0..<5).map { Cell(0, $0) } + (0..<5).map { Cell($0, 4) })
        #expect(!BingoEngine.evaluate(try pattern("Letter L").rule, marked: turned).isWinner)
        let crazy = try pattern("Crazy L").rule
        #expect(crazy.placements.count == 4, "One L in each corner")
        #expect(BingoEngine.evaluate(crazy, marked: turned).isWinner)
        #expect(try pattern("Crazy T").rule.placements.count == 4, "A T along each edge")
    }

    @Test func doubleBingoNeedsTwoLines() throws {
        let rule = try pattern("Double bingo").rule
        let topRow = Set((0..<5).map { Cell(0, $0) })
        let bColumn = Set((0..<5).map { Cell($0, 0) })
        #expect(!BingoEngine.evaluate(rule, marked: topRow).isWinner)
        #expect(BingoEngine.evaluate(rule, marked: topRow.union(bColumn)).isWinner)
    }

    @Test func builtInsSurviveSavingAndLoading() throws {
        let data = try JSONEncoder().encode(SavedPattern.cruiseLibrary)
        #expect(try JSONDecoder().decode([SavedPattern].self, from: data) == SavedPattern.cruiseLibrary)
    }
}
