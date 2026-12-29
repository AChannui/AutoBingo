import Testing
@testable import BingoRecognition

@Suite("The number in the FREE square")
struct CardNumberReaderTests {
    private func read(_ words: String...) -> String? {
        CardNumberReader.number(in: words.map { FreeSquareText(text: $0) })
    }

    @Test func pickedOutOfTheOtherText() {
        #expect(read("FREE", "68478", "CAPITOL") == "68478")
        #expect(read("FREE 129045") == "129045")
        #expect(read("FREE68478") == "68478")
        #expect(read(".67309") == "67309")
        // Leading zeros are part of the number.
        #expect(read("00123") == "00123")
    }

    @Test func doubtfulTextIsLeftOut() {
        #expect(read("FREE") == nil)
        #expect(read("6847B") == nil)
        #expect(read("34") == nil)
        #expect(read("123456789") == nil)
        // Two different numbers: no way to tell which is the card's.
        #expect(read("68478", "68728") == nil)
        #expect(CardNumberReader.number(in: [FreeSquareText(text: "68478", confidence: 0.3)]) == nil)
    }

    @Test func textInTheSquaresAroundItIsIgnored() {
        #expect(CardNumberReader.number(in: [FreeSquareText(text: "68478", x: 0.05)]) == nil)
        #expect(CardNumberReader.number(in: [FreeSquareText(text: "68478", y: 0.95)]) == nil)
    }

    @Test func looksMustAgree() {
        #expect(CardNumberReader.agreed(["68478", "68478", nil]) == "68478")
        #expect(CardNumberReader.agreed(["68478", nil, nil]) == nil)
        #expect(CardNumberReader.agreed(["68478", "68478", "68476"]) == nil)
        #expect(CardNumberReader.agreed([nil, nil, nil]) == nil)
    }

    /// Numbers in slot order: left column top to bottom, then the right.
    private func droppingMisfits(_ numbers: [String?]) -> [String?] {
        let known = Dictionary(uniqueKeysWithValues: zip(SheetSlot.all, numbers).compactMap { slot, number in
            number.map { (slot, $0) }
        })
        let kept = CardNumberReader.droppingMisfits(known)
        return SheetSlot.all.map { kept[$0] }
    }

    @Test func numberThatBreaksTheSheetsPatternIsLeftOut() {
        let sheet = ["66779", "67029", "67279", "66789", "67039", "67289"]
        #expect(droppingMisfits(sheet) == sheet)
        #expect(droppingMisfits(Array(sheet[..<5]) + ["87289"]) == Array(sheet[..<5]) + [nil])
        #expect(droppingMisfits(["86779"] + Array(sheet[1...])) == [nil] + Array(sheet[1...]))
        // One card already missing: the others still show the pattern.
        #expect(droppingMisfits([nil, "67029", "67279", "66789", "67039", "87289"])
            == [nil, "67029", "67279", "66789", "67039", nil])
    }

    @Test func sheetsWithoutAPatternKeepEveryNumber() {
        let mixed: [String?] = ["10234", "58211", "33412", "90177", "20468", "71935"]
        #expect(droppingMisfits(mixed) == mixed)
        // Too few cards to tell what the pattern is.
        let few: [String?] = ["66779", "67029", nil, "87289", nil, nil]
        #expect(droppingMisfits(few) == few)
    }

    @Test func rescanKeepsTheEarlierNumberUnlessItFindsOne() {
        let earlier = BoardReading(numbers: sampleNumbers, uncertainCells: [], cardNumber: "68478")
        #expect(BoardReading(numbers: sampleNumbers, uncertainCells: []).fillingGaps(from: earlier).cardNumber == "68478")
        #expect(BoardReading(numbers: sampleNumbers, uncertainCells: [], cardNumber: "68728")
            .fillingGaps(from: earlier).cardNumber == "68728")
    }
}
