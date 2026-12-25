import Foundation
import Testing
@testable import BingoKit

@Suite("Pattern library: favorites, edits and removal")
struct PatternLibraryTests {
    let anchor = WinningRule(
        name: "Anchor",
        pattern: .shape(PatternShape(rows: ["..X..", "..X..", "..X..", "X.X.X", ".XXX."]),
                        placement: .exactlyAsDrawn, orientation: .fixed)
    )

    private func builtIn(_ name: String) throws -> SavedPattern {
        try #require(SavedPattern.cruiseLibrary.first { $0.name == name })
    }

    @Test func defaultIsFiveInARow() throws {
        let five = try builtIn("Five in a row")
        #expect(five.id == SavedPattern.defaultPatternID)
        #expect(five.isDefault)
    }

    @Test func favoritesKeepStarOrderAndSkipMissing() throws {
        var list = SavedPatternList()
        let own = list.save(anchor)
        let frame = try builtIn("Picture frame")
        list.setFavorite(frame.id, true)
        list.setFavorite(own.id, true)
        list.setFavorite(UUID(), true)  // unknown ids are ignored
        #expect(list.favorites.map(\.name) == ["Picture frame", "Anchor"])
        list.setFavorite(frame.id, false)
        #expect(list.favorites.map(\.name) == ["Anchor"])
        list.remove(id: own.id)
        #expect(list.favorites.isEmpty)
    }

    @Test func editingABuiltInKeepsItsIDAndCanBeRestored() throws {
        var list = SavedPatternList()
        let letterL = try builtIn("Letter L")
        list.setFavorite(letterL.id, true)
        var changed = letterL.rule
        changed.name = "Big L"
        changed.occurrence = .all
        let updated = list.update(id: letterL.id, rule: changed)
        #expect(updated)
        #expect(list.isEdited(letterL.id))
        #expect(list.pattern(id: letterL.id)?.name == "Big L")
        #expect(list.librarySections.flatMap(\.patterns).contains { $0.id == letterL.id && $0.name == "Big L" })
        #expect(list.favorites.first?.name == "Big L")
        #expect(list.patterns.isEmpty, "Editing a cruise pattern doesn't add an own pattern")
        list.restoreBuiltIn(letterL.id)
        #expect(!list.isEdited(letterL.id))
        #expect(list.pattern(id: letterL.id) == letterL)
    }

    @Test func savingABuiltInUnchangedIsNotAnEdit() throws {
        var list = SavedPatternList()
        let frame = try builtIn("Picture frame")
        let updated = list.update(id: frame.id, rule: frame.rule)
        #expect(updated)
        #expect(!list.isEdited(frame.id))
    }

    @Test func defaultPatternCannotBeEditedOrRemoved() {
        var list = SavedPatternList()
        var changed = WinningRule.fiveInARow
        changed.occurrence = .atLeast(2)
        let updated = list.update(id: SavedPattern.defaultPatternID, rule: changed)
        #expect(!updated)
        list.removeFromLibrary(id: SavedPattern.defaultPatternID)
        #expect(!list.isHidden(SavedPattern.defaultPatternID))
        #expect(list.pattern(id: SavedPattern.defaultPatternID)?.rule == .fiveInARow)
    }

    @Test func editingOwnPatternKeepsIDAndRefusesTakenName() {
        var list = SavedPatternList()
        let own = list.save(anchor)
        list.save(.blackout)
        var renamed = anchor
        renamed.name = "Ship's anchor"
        let updated = list.update(id: own.id, rule: renamed)
        #expect(updated)
        #expect(list.pattern(id: own.id)?.name == "Ship's anchor")
        renamed.name = "blackout"
        let updatedToTakenName = list.update(id: own.id, rule: renamed)
        #expect(!updatedToTakenName)
    }

    @Test func copyMakesAnOwnPatternWithAFreeName() throws {
        var list = SavedPatternList()
        let frame = try builtIn("Picture frame")
        let firstCopy = list.copy(id: frame.id)
        let secondCopy = list.copy(id: frame.id)
        let first = try #require(firstCopy)
        let second = try #require(secondCopy)
        #expect(first.name == "Picture frame copy")
        #expect(second.name == "Picture frame copy 2")
        #expect(first.id != frame.id)
        #expect(list.patterns.count == 2)
    }

    @Test func removingABuiltInHidesItUntilShownAgain() throws {
        var list = SavedPatternList()
        let kite = try builtIn("Kite")
        list.setFavorite(kite.id, true)
        list.removeFromLibrary(id: kite.id)
        #expect(list.isHidden(kite.id))
        #expect(!list.librarySections.flatMap(\.patterns).contains { $0.id == kite.id })
        #expect(list.hiddenBuiltIns.map(\.name) == ["Kite"])
        #expect(list.favorites.isEmpty)
        #expect(list.pattern(id: kite.id) != nil, "A rule already in use keeps its name")
        list.showBuiltIn(kite.id)
        #expect(list.librarySections.flatMap(\.patterns).contains { $0.id == kite.id })
    }

    @Test func removingOwnPatternDeletesIt() {
        var list = SavedPatternList()
        let own = list.save(anchor)
        list.removeFromLibrary(id: own.id)
        #expect(list.patterns.isEmpty)
        #expect(list.pattern(id: own.id) == nil)
    }

    @Test func roundTripsAndLoadsOldFiles() throws {
        var list = SavedPatternList()
        let own = list.save(anchor)
        let kite = try builtIn("Kite")
        let frame = try builtIn("Picture frame")
        list.setFavorite(own.id, true)
        list.removeFromLibrary(id: kite.id)
        var edited = frame.rule
        edited.name = "Frame"
        list.update(id: frame.id, rule: edited)
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(SavedPatternList.self, from: data) == list)

        // A file from before favorites existed: just the patterns.
        let old = try JSONEncoder().encode(["patterns": list.patterns])
        let loaded = try JSONDecoder().decode(SavedPatternList.self, from: old)
        #expect(loaded.patterns == list.patterns)
        #expect(loaded.favoriteIDs.isEmpty && loaded.hiddenBuiltInIDs.isEmpty && loaded.builtInEdits.isEmpty)
    }
}
