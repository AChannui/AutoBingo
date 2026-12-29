/// One piece of text found in or near a card's FREE square, with its middle as a fraction (0–1)
/// of the picture that was read, measured from the top-left.
public struct FreeSquareText: Hashable, Sendable {
    public var text: String
    public var x: Double
    public var y: Double
    public var confidence: Double

    public init(text: String, x: Double = 0.5, y: Double = 0.5, confidence: Double = 1) {
        self.text = text
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

/// Picks the card's own printed number ("68478") out of the text in its FREE square.
///
/// There's nothing on the card to check this number against, unlike a bingo number and its column,
/// so a wrong one would look just as good as a right one. Anything doubtful is left out instead:
/// the person can type it in.
public enum CardNumberReader {
    /// Long enough that two bingo numbers can't be mistaken for one (they have at most two digits).
    static let digitCounts = 4...8
    static let minimumConfidence = 0.5
    /// How far from the edges the text's middle must be, so numbers in the squares around the
    /// FREE square don't count.
    static let edge = 0.2

    /// The number in one look at the square, or nil if there isn't exactly one.
    public static func number(in texts: [FreeSquareText]) -> String? {
        let found = Set(texts.flatMap { text -> [String] in
            guard text.confidence >= minimumConfidence,
                  (edge...(1 - edge)).contains(text.x), (edge...(1 - edge)).contains(text.y) else { return [] }
            return text.text.split(whereSeparator: \.isWhitespace).compactMap { number(from: String($0)) }
        })
        return found.count == 1 ? found.first : nil
    }

    /// "68478", ".67309" and "FREE68478" have a number. "6847B" doesn't: a letter in the middle of
    /// the digits means one of them was probably misread.
    static func number(from word: String) -> String? {
        var word = word.uppercased()[...]
        if word.hasPrefix("FREE") { word = word.dropFirst(4) }
        func isEdgeMark(_ character: Character) -> Bool { !character.isLetter && !character.isNumber }
        word = word.drop(while: isEdgeMark)
        while let last = word.last, isEdgeMark(last) { word.removeLast() }
        guard digitCounts.contains(word.count), word.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return String(word)
    }

    /// The number the looks agree on: seen at least twice, with nothing else ever seen. Going by
    /// the majority isn't safe: on a soft photo most looks can make the same mistake.
    public static func agreed(_ looks: [String?]) -> String? {
        let seen = looks.compactMap { $0 }
        guard seen.count >= 2, Set(seen).count == 1 else { return nil }
        return seen[0]
    }

    /// Leaves out a number that breaks the pattern of its sheet. The cards on a printed sheet are
    /// usually numbered in even steps (10 more on the right, 250 more for each card down), so when
    /// all the others fit steps like that exactly and one doesn't, that one was misread.
    /// Without such a pattern, every number is kept.
    static func droppingMisfits(_ numbers: [SheetSlot: String]) -> [SheetSlot: String] {
        guard !followsSteps(numbers) else { return numbers }
        let misfits = numbers.keys.filter { slot in followsSteps(numbers.filter { $0.key != slot }) }
        guard misfits.count == 1 else { return numbers }
        return numbers.filter { $0.key != misfits[0] }
    }

    /// Whether one step across and one step down explain every number. Needs four or more: any
    /// three would fit.
    private static func followsSteps(_ numbers: [SheetSlot: String]) -> Bool {
        let cards = numbers.compactMap { slot, number in Double(number).map { (slot, $0) } }
        guard cards.count >= 4 else { return false }
        let features = cards.map { (1.0, Double($0.0.side), Double($0.0.position)) }
        guard let steps = GridModel.leastSquares(features, cards.map(\.1)) else { return false }
        return zip(features, cards).allSatisfy { feature, card in
            abs(steps.0 + steps.1 * feature.1 + steps.2 * feature.2 - card.1) < 0.1
        }
    }
}
