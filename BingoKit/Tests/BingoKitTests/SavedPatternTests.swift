import Foundation
import Testing
@testable import BingoKit

@Suite("Saved patterns")
struct SavedPatternTests {
    let anchor = WinningRule(
        name: "Anchor",
        pattern: .shape(PatternShape(rows: ["..X..", "..X..", "..X..", "X.X.X", ".XXX."]),
                        placement: .exactlyAsDrawn, orientation: .fixed)
    )

    @Test func savesNewestFirst() {
        var list = SavedPatternList()
        list.save(anchor, at: Date(timeIntervalSince1970: 1))
        list.save(.blackout, at: Date(timeIntervalSince1970: 2))
        #expect(list.patterns.map(\.name) == ["Blackout", "Anchor"])
    }

    @Test func savingSameNameReplacesAndKeepsID() {
        var list = SavedPatternList()
        let first = list.save(anchor)
        list.save(.blackout)
        var tweaked = anchor
        tweaked.name = "  anchor "
        tweaked.occurrence = .all
        let second = list.save(tweaked)
        #expect(list.patterns.count == 2)
        #expect(second.id == first.id)
        #expect(list.patterns.first?.id == first.id)
        #expect(list.patterns.first?.rule.occurrence == .all)
        #expect(list.patterns.first?.name == "anchor")
    }

    @Test func findsByNameAndByRule() {
        var list = SavedPatternList()
        list.save(anchor)
        #expect(list.pattern(named: "ANCHOR ")?.rule == anchor)
        var renamed = anchor
        renamed.name = "Something else"
        #expect(list.pattern(matching: renamed)?.name == "Anchor")
        #expect(list.pattern(matching: .fiveInARow) == nil)
    }

    @Test func renameAndRemove() {
        var list = SavedPatternList()
        let a = list.save(anchor)
        let b = list.save(.blackout)
        let takenName = list.rename(id: a.id, to: "blackout")
        let blankName = list.rename(id: a.id, to: "   ")
        let newName = list.rename(id: a.id, to: "Ship's anchor")
        #expect(!takenName)
        #expect(!blankName)
        #expect(newName)
        #expect(list.pattern(named: "Ship's anchor")?.id == a.id)
        list.remove(id: b.id)
        #expect(list.patterns.map(\.id) == [a.id])
    }

    @Test func roundTripsThroughJSON() throws {
        var list = SavedPatternList()
        list.save(anchor)
        list.save(WinningRule(name: "B and O", pattern: .columns([.b, .o]), occurrence: .all))
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(SavedPatternList.self, from: data) == list)
    }
}
