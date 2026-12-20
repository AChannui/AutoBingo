import BingoKit

/// Where a card sits on a sheet of six: two columns side by side, three cards stacked in each.
public struct SheetSlot: Hashable, Sendable, Comparable {
    /// 0 = left column, 1 = right column.
    public let side: Int
    /// 0 = top card, 1 = middle, 2 = bottom.
    public let position: Int

    public init(side: Int, position: Int) {
        self.side = side
        self.position = position
    }

    public static let sides = 2
    public static let cardsPerSide = 3

    /// All six slots: the left column top to bottom, then the right.
    public static let all: [SheetSlot] = (0..<sides).flatMap { side in
        (0..<cardsPerSide).map { SheetSlot(side: side, position: $0) }
    }

    public static func < (lhs: SheetSlot, rhs: SheetSlot) -> Bool {
        (lhs.side, lhs.position) < (rhs.side, rhs.position)
    }
}

/// An area of a photo in fractions (0–1), measured from the top-left corner.
public struct PhotoArea: Hashable, Sendable {
    public var minX, minY, maxX, maxY: Double

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }
}

/// The numbers that belong to one card of the sheet, and the part of the photo it covers.
public struct SheetCardTokens: Hashable, Sendable {
    public var slot: SheetSlot
    public var tokens: [NumberToken]
    /// The card's 5×5 squares plus a small margin.
    public var area: PhotoArea
}

public enum SheetReaderSettings {
    /// Numbers shorter than this share of the cards' own number height are ignored
    /// (a bingo tablet in the background, serial numbers).
    public static let minRelativeHeight = 0.65
    /// If one 5-column layout explains every number this well (in columns, root-mean-square),
    /// the photo shows a single column of cards rather than two.
    public static let singleSideError = 0.5
    /// Rows this many row-heights apart can't be on the same card (a card spans 4).
    public static let maxCardSpan = 4.5
    /// How far past the outer numbers' centers a card's area reaches, in squares.
    public static let margin = 0.7
}

/// Sorts the numbers found in one photo of six cards into the card each belongs to.
///
/// How it works:
/// 1. Drop small text. The cards' numbers are the biggest numbers in the photo.
/// 2. Split left from right. A number's value tells its column (B = 1–15, …), so on either side
///    the columns must run B I N G O from left to right. Try many dividing lines, slightly slanted
///    ones too, and keep the one where that fits best on both sides.
/// 3. On each side, find the rows of numbers, then the three cards: runs of up to five rows
///    with the wider gaps (the cards' headers) between them.
///
/// Only positions and values are used, so card color, header style and a missed "FREE" don't
/// matter, and the two sides don't need to line up.
public enum SheetReader {
    /// The cards found, in slot order. Slots with no numbers are left out.
    public static func partition(_ tokens: [NumberToken]) -> [SheetCardTokens] {
        let large = droppingSmallText(tokens)
        let numbers = large.filter { $0.column != nil }
        let frees = large.filter { $0.column == nil }
        return splitSides(numbers).enumerated().flatMap { side, sideNumbers in
            cards(side: side, numbers: sideNumbers, frees: frees)
        }
    }

    /// Merges several looks at the same card into one list without repeats. The same number seen in
    /// the same spot counts once. Different numbers in one spot are all kept, most often
    /// seen first, so `BoardGridReader` uses that one and marks the square for checking.
    static func combine(_ looks: [[NumberToken]], cardArea: PhotoArea) -> [NumberToken] {
        // Half a square: the area is the 5×5 squares (4 steps between centers) plus margins.
        let squares = 4 + 2 * SheetReaderSettings.margin
        let nearX = cardArea.width / squares / 2, nearY = cardArea.height / squares / 2
        var merged: [(token: NumberToken, timesSeen: Int)] = []
        for token in looks.flatMap(droppingSmallText) {
            if let index = merged.firstIndex(where: {
                $0.token.value == token.value && abs($0.token.x - token.x) < nearX && abs($0.token.y - token.y) < nearY
            }) {
                merged[index].timesSeen += 1
            } else {
                merged.append((token, 1))
            }
        }
        return merged.sorted { $0.timesSeen > $1.timesSeen }.map(\.token)
    }

    /// Ways to cut a strip around an empty square: along its row or its column, reaching this
    /// far (in squares) either side of the middle.
    enum Strip {
        case row(Double), column(Double)
    }

    /// Strips of the photo through the squares that are still empty: a lone digit is easier for
    /// text recognition in a single line of numbers with nothing on either side.
    /// Empty if the card's grid couldn't be worked out.
    static func strips(_ strip: Strip, throughEmptySquaresOf reading: BoardReading, tokens: [NumberToken]) -> [PhotoArea] {
        guard let model = GridModel.fit(anchors: BoardGridReader.anchors(in: tokens)) else { return [] }
        let empty = Cell.all.filter { !$0.isCenter && reading.numbers[$0.index] == nil }
        let margin = SheetReaderSettings.margin
        switch strip {
        case .row(let reach):
            return Set(empty.map(\.row)).sorted().map {
                model.photoArea(columns: (-margin, 4 + margin), rows: (Double($0) - reach, Double($0) + reach))
            }
        case .column(let reach):
            return Set(empty.map(\.column)).sorted().map {
                model.photoArea(columns: (Double($0) - reach, Double($0) + reach), rows: (-margin, 4 + margin))
            }
        }
    }

    /// Where the card is in a photo of just one card, or nil if its grid couldn't be worked out.
    static func cardArea(_ tokens: [NumberToken]) -> PhotoArea? {
        let margin = SheetReaderSettings.margin
        return GridModel.fit(anchors: BoardGridReader.anchors(in: tokens))?.photoArea(columns: (-margin, 4 + margin), rows: (-margin, 4 + margin))
    }

    // MARK: Step 1 — small text

    /// "FREE" is printed smaller than the numbers, so it always stays; it's only used if it
    /// turns out to be inside a card.
    static func droppingSmallText(_ tokens: [NumberToken]) -> [NumberToken] {
        let heights = tokens.filter { $0.column != nil }.compactMap(\.height).sorted()
        guard !heights.isEmpty else { return tokens }
        // Three quarters of the way up is a card number even when a tablet adds lots of small ones.
        let typical = heights[min(heights.count - 1, heights.count * 3 / 4)]
        return tokens.filter { token in
            guard token.column != nil, let height = token.height else { return true }
            return height >= typical * SheetReaderSettings.minRelativeHeight
        }
    }

    // MARK: Step 2 — left and right

    /// The numbers of the left column of cards, then of the right.
    static func splitSides(_ numbers: [NumberToken]) -> [[NumberToken]] {
        let smallestSide = 10
        guard numbers.count >= smallestSide * 2 else { return [numbers, []] }
        if let whole = ColumnFit(numbers), whole.rms <= SheetReaderSettings.singleSideError {
            return [numbers, []]
        }

        var best: (error: Double, sides: [[NumberToken]])?
        for step in -6...6 {
            let slant = Double(step) * 0.05
            let sorted = numbers.sorted { $0.x - slant * $0.y < $1.x - slant * $1.y }
            // Running totals from both ends make every cut cheap to check.
            let leftFits = runningFits(sorted)
            let rightFits = runningFits(sorted.reversed())
            for cut in smallestSide...(sorted.count - smallestSide) {
                guard let left = leftFits[cut - 1], let right = rightFits[sorted.count - cut - 1] else { continue }
                let error = left.squaredError + right.squaredError
                if best == nil || error < best!.error {
                    best = (error, [Array(sorted[..<cut]), Array(sorted[cut...])])
                }
            }
        }
        return best?.sides ?? [numbers, []]
    }

    /// The fit of the first number, the first two, the first three, and so on.
    private static func runningFits(_ numbers: [NumberToken]) -> [ColumnFit?] {
        var sums = ColumnFit.Sums()
        return numbers.map { number in
            sums.add(number)
            return ColumnFit(sums)
        }
    }

    /// Straight-line fit of "which column is this number from" against its position. The column
    /// rises left to right on a real card, so fits that fall are rejected.
    struct ColumnFit {
        /// Least-squares totals for column = c0 + c1·x + c2·y.
        struct Sums {
            var count = 0.0, x = 0.0, y = 0.0, xx = 0.0, xy = 0.0, yy = 0.0
            var column = 0.0, xColumn = 0.0, yColumn = 0.0, columnSquared = 0.0

            mutating func add(_ token: NumberToken) {
                let value = Double(token.column ?? 0)
                count += 1
                x += token.x
                y += token.y
                xx += token.x * token.x
                xy += token.x * token.y
                yy += token.y * token.y
                column += value
                xColumn += token.x * value
                yColumn += token.y * value
                columnSquared += value * value
            }
        }

        let c: (Double, Double, Double)
        let squaredError: Double
        let rms: Double

        init?(_ numbers: [NumberToken]) {
            var sums = Sums()
            for number in numbers { sums.add(number) }
            self.init(sums)
        }

        init?(_ s: Sums) {
            guard s.count >= 3, let c = GridModel.solve([
                [s.count, s.x, s.y, s.column],
                [s.x, s.xx, s.xy, s.xColumn],
                [s.y, s.xy, s.yy, s.yColumn],
            ]), c.1 > 0 else { return nil }
            self.c = c
            squaredError = max(0, s.columnSquared - c.0 * s.column - c.1 * s.xColumn - c.2 * s.yColumn)
            rms = (squaredError / s.count).squareRoot()
        }

        /// Fractional column (0 = B … 4 = O) at a spot in the photo.
        func column(_ token: NumberToken) -> Double { c.0 + c.1 * token.x + c.2 * token.y }
    }

    // MARK: Step 3 — rows and cards

    private static func cards(side: Int, numbers: [NumberToken], frees: [NumberToken]) -> [SheetCardTokens] {
        guard let columns = ColumnFit(numbers) else { return [] }
        let isInColumns = { (token: NumberToken) in (-0.6...4.6).contains(columns.column(token)) }
        let onCards = numbers.filter(isInColumns)
        let tilt = rowTilt(onCards)
        let level = { (token: NumberToken) in token.y - tilt * token.x }

        let rows = self.rows(onCards, level: level)
        guard let rowHeight = typicalGap(rows, level: level) else { return [] }
        let centers = rows.map { $0.map(level).reduce(0, +) / Double($0.count) }
        let runs = cardRuns(centers: centers, counts: rows.map(\.count), rowHeight: rowHeight)

        var result: [SheetCardTokens] = []
        var position = 0
        for (index, run) in runs.enumerated() {
            let top = centers[run.lowerBound], bottom = centers[run.upperBound]
            if index > 0 {
                // Cards are about 7 rows apart. Twice that means the card between wasn't found.
                let previous = runs[index - 1]
                let apart = (top + bottom - centers[previous.lowerBound] - centers[previous.upperBound]) / 2
                position += apart > rowHeight * 10 ? 2 : 1
            }
            guard position < SheetSlot.cardsPerSide else { break }

            // Make room for rows that weren't found: a card always spans four row-heights.
            let missing = max(0, 4 * rowHeight - (bottom - top))
            let reach = rowHeight * SheetReaderSettings.margin + missing
            let tokens = rows[run].flatMap { $0 } + frees.filter {
                isInColumns($0) && (top...bottom).contains(level($0))
            }
            result.append(SheetCardTokens(
                slot: SheetSlot(side: side, position: position),
                tokens: tokens,
                area: area(from: top - reach, to: bottom + reach, tilt: tilt, columns: columns)
            ))
        }
        return result
    }

    /// How much a row of numbers climbs or drops across the photo. At the right tilt the
    /// numbers line up into rows with clear gaps between, which makes the squared gaps largest.
    static func rowTilt(_ numbers: [NumberToken]) -> Double {
        let tilts = (-40...40).map { Double($0) * 0.01 }.sorted { abs($0) < abs($1) }
        func clearness(_ tilt: Double) -> Double {
            let levels = numbers.map { $0.y - tilt * $0.x }.sorted()
            return zip(levels, levels.dropFirst()).reduce(0) { $0 + ($1.1 - $1.0) * ($1.1 - $1.0) }
        }
        return tilts.max { clearness($0) < clearness($1) } ?? 0
    }

    /// Groups numbers at about the same height, top to bottom. Single stray numbers are dropped.
    private static func rows(_ numbers: [NumberToken], level: (NumberToken) -> Double) -> [[NumberToken]] {
        let sorted = numbers.sorted { level($0) < level($1) }
        guard let first = sorted.first, let last = sorted.last else { return [] }
        // Fifteen rows plus two headers is about 18 row-heights; a third of one separates rows.
        let newRowGap = (level(last) - level(first)) / 18 / 3
        var rows: [[NumberToken]] = [[first]]
        for token in sorted.dropFirst() {
            if level(token) - level(rows[rows.count - 1].last!) > newRowGap {
                rows.append([token])
            } else {
                rows[rows.count - 1].append(token)
            }
        }
        return rows.filter { $0.count >= 2 }
    }

    private static func typicalGap(_ rows: [[NumberToken]], level: (NumberToken) -> Double) -> Double? {
        let centers = rows.map { $0.map(level).reduce(0, +) / Double($0.count) }
        let gaps = zip(centers, centers.dropFirst()).map { $1 - $0 }.sorted()
        return gaps.isEmpty ? nil : gaps[gaps.count / 2]
    }

    /// Picks up to three runs of rows, each short enough to be one card, that cover the most
    /// numbers. Between equal choices, the one with the widest gaps between runs wins.
    static func cardRuns(centers: [Double], counts: [Int], rowHeight: Double) -> [ClosedRange<Int>] {
        func best(from start: Int, cardsLeft: Int) -> (score: Double, runs: [ClosedRange<Int>]) {
            guard start < centers.count, cardsLeft > 0 else { return (0, []) }
            var result = best(from: start + 1, cardsLeft: cardsLeft)   // leave this row out
            var covered = 0.0
            for end in start..<min(start + 5, centers.count) {
                guard centers[end] - centers[start] <= rowHeight * SheetReaderSettings.maxCardSpan else { break }
                covered += Double(counts[end])
                let rest = best(from: end + 1, cardsLeft: cardsLeft - 1)
                // Small next to the count of numbers covered, so it only settles ties.
                let gap = end + 1 < centers.count ? min(3, (centers[end + 1] - centers[end]) / rowHeight) * 0.1 : 0
                // Don't cut a card in two just for that gap.
                let score = covered + gap - 0.5 + rest.score
                if score > result.score { result = (score, [start...end] + rest.runs) }
            }
            return result
        }
        return best(from: 0, cardsLeft: SheetSlot.cardsPerSide).runs
    }

    /// The upright rectangle around a card's squares, allowing for its tilt and slanted sides.
    private static func area(from top: Double, to bottom: Double, tilt: Double, columns: ColumnFit) -> PhotoArea {
        let margin = SheetReaderSettings.margin
        var xs: [Double] = [], ys: [Double] = []
        for edge in [-margin, 4 + margin] {
            for level in [top, bottom] {
                // Where the line "column == edge" crosses the line "y == level + tilt·x".
                let (c0, cx, cy) = columns.c
                let x = (edge - c0 - cy * level) / (cx + cy * tilt)
                xs.append(x)
                ys.append(level + tilt * x)
            }
        }
        func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
        return PhotoArea(minX: clamp(xs.min()!), minY: clamp(ys.min()!), maxX: clamp(xs.max()!), maxY: clamp(ys.max()!))
    }
}

private extension GridModel {
    /// The upright rectangle around this range of columns and rows.
    func photoArea(columns: (Double, Double), rows: (Double, Double)) -> PhotoArea {
        let corners = [columns.0, columns.1].flatMap { column in
            [rows.0, rows.1].map { photoPosition(column: column, row: $0) }
        }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return PhotoArea(minX: max(0, xs.min()!), minY: max(0, ys.min()!), maxX: min(1, xs.max()!), maxY: min(1, ys.max()!))
    }
}

private extension NumberToken {
    /// Which column the number belongs to (0 = B … 4 = O); nil for FREE.
    var column: Int? {
        guard case .number(let n) = value else { return nil }
        return BingoColumn(number: n)?.rawValue
    }
}
