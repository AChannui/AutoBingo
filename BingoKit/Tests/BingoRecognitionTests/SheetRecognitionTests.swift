import BingoKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
@testable import BingoRecognition

/// Six different valid cards: `sampleCard` with every number moved along inside its column.
private let sheetCards: [[[Int?]]] = (0..<6).map { shift in
    sampleCard.map { row in
        row.map { number in number.map { ($0 - 1) / 15 * 15 + (($0 - 1) % 15 + shift) % 15 + 1 } }
    }
}

/// Tokens for a sheet laid out like the real ones: cards of big numbers, three per side with a
/// header's gap between them, the right side starting a little higher than the left.
private func sheetTokens(tilt: Double = 0, rightOffset: Double = -0.04, skipping: Set<SheetSlot> = []) -> [NumberToken] {
    let spacing = 0.034
    return SheetSlot.all.enumerated().filter { !skipping.contains($0.element) }.flatMap { index, slot in
        gridTokens(
            sheetCards[index],
            origin: (0.2 + Double(slot.side) * 0.3, 0.2 + Double(slot.position) * 0.22 + (slot.side == 1 ? rightOffset : 0)),
            spacing: spacing
        )
    }.map { token in
        var copy = token
        // Turn the whole sheet around the middle of the photo.
        let angle = tilt * .pi / 180, x = token.x - 0.5, y = token.y - 0.5
        copy.x = 0.5 + x * cos(angle) - y * sin(angle)
        copy.y = 0.5 + x * sin(angle) + y * cos(angle)
        copy.height = token.value == .free ? 0.01 : 0.024
        return copy
    }
}

/// Splits the tokens into cards and reads each one; unfound slots are missing.
private func readSheet(_ tokens: [NumberToken]) -> [SheetSlot: [Int?]] {
    Dictionary(uniqueKeysWithValues: SheetReader.partition(tokens).map { ($0.slot, BoardGridReader.read($0.tokens).numbers) })
}

private func expectedSheet(skipping: Set<SheetSlot> = []) -> [SheetSlot: [Int?]] {
    Dictionary(uniqueKeysWithValues: zip(SheetSlot.all, sheetCards.map { $0.flatMap { $0 } }).filter { !skipping.contains($0.0) })
}

@Suite("Splitting a sheet into cards")
struct SheetReaderTests {
    @Test(arguments: [-0.1, -0.04, 0, 0.02, 0.09])
    func sidesNeedNotLineUp(rightOffset: Double) {
        #expect(readSheet(sheetTokens(rightOffset: rightOffset)) == expectedSheet())
    }

    @Test(arguments: [-8.0, -3.0, 3.0, 8.0])
    func tiltedSheet(degrees: Double) {
        #expect(readSheet(sheetTokens(tilt: degrees)) == expectedSheet())
    }

    @Test func missingFreeTextDoesNotMatter() {
        var tokens = sheetTokens()
        tokens.removeAll { $0.value == .free }
        #expect(readSheet(tokens) == expectedSheet())
    }

    @Test func smallNumbersFromATabletAreIgnored() {
        // A bingo tablet below the sheet: lots of valid numbers, but small.
        let tablet = (0..<75).map { index in
            NumberToken(value: .number(index + 1), x: 0.1 + Double(index % 15) * 0.05, y: 0.9 + Double(index / 15) * 0.02, height: 0.011)
        }
        #expect(readSheet(sheetTokens() + tablet) == expectedSheet())
    }

    @Test func strayLargeNumbersAreLeftOut() {
        let strays = [
            NumberToken(value: .number(12), x: 0.03, y: 0.05, height: 0.03),
            NumberToken(value: .number(70), x: 0.95, y: 0.97, height: 0.03),
        ]
        #expect(readSheet(sheetTokens() + strays) == expectedSheet())
    }

    @Test func missingRowKeepsCardsApart() {
        // Lose the whole bottom row of the top-left card.
        let lost = Set(sheetCards[0][4].compactMap { $0 }.map(TokenValue.number))
        let topLeft = expectedSheet()[SheetSlot(side: 0, position: 0)]!
        let tokens = sheetTokens().filter { !($0.x < 0.4 && (0.32...0.35).contains($0.y) && lost.contains($0.value)) }
        #expect(tokens.count == sheetTokens().count - 5)

        let cards = SheetReader.partition(tokens)
        #expect(cards.map(\.slot) == SheetSlot.all)
        #expect(cards[0].tokens.count == topLeft.count - 5)
        // The area still reaches the missing row, so a closer look can find it.
        #expect(cards[0].area.maxY > 0.2 + 4 * 0.034)
        for card in cards.dropFirst() {
            #expect(BoardGridReader.read(card.tokens).numbers == expectedSheet()[card.slot])
        }
    }

    @Test func missingMiddleCardLeavesItsSlotEmpty() {
        let middle: Set = [SheetSlot(side: 1, position: 1)]
        #expect(readSheet(sheetTokens(skipping: middle)) == expectedSheet(skipping: middle))
    }

    @Test func oneColumnOfCards() {
        let right = Set(SheetSlot.all.filter { $0.side == 1 })
        #expect(readSheet(sheetTokens(skipping: right)) == expectedSheet(skipping: right))
    }

    @Test func nothingFound() {
        #expect(SheetReader.partition([]).isEmpty)
        #expect(SheetReader.partition([NumberToken(value: .number(5), x: 0.5, y: 0.5)]).isEmpty)
    }

    @Test func looksAreMergedWithoutRepeatsAndMajorityWins() {
        let area = PhotoArea(minX: 0.1, minY: 0.15, maxX: 0.8, maxY: 0.85)
        let misread = gridTokens().map { token in
            var copy = token
            if token.value == .number(47) { copy.value = .number(41 + 8) }
            return copy
        }
        let merged = SheetReader.combine([misread, gridTokens(), gridTokens()], cardArea: area)
        #expect(merged.count == 26)
        let reading = BoardGridReader.read(merged)
        #expect(reading.numbers == sampleNumbers)
        #expect(reading.uncertainCells == [Cell(1, 3)])
    }
}

/// The real photos the feature was built for. They're personal, so they aren't in git: these
/// tests are skipped on a computer that doesn't have them.
@Suite("Real photos of sheets", .serialized)
struct SheetPhotoTests {
    static let folder = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../TestPhotos").standardizedFileURL

    static func url(_ name: String) -> URL { folder.appending(path: "\(name).jpeg") }

    /// What's printed on each card, typed in by looking at the photos. Left column first.
    static let printed: [String: [[[Int?]]]] = [
        "IMG_2347": [
            [[4, 30, 42, 59, 64], [12, 20, 39, 53, 73], [11, 17, nil, 55, 63], [10, 28, 43, 47, 66], [9, 25, 36, 51, 74]],
            [[3, 25, 35, 46, 68], [12, 18, 33, 55, 62], [15, 26, nil, 58, 71], [5, 30, 42, 50, 67], [1, 22, 44, 56, 75]],
            [[14, 18, 37, 53, 68], [1, 27, 42, 55, 61], [8, 16, nil, 50, 64], [12, 20, 31, 49, 74], [10, 22, 39, 57, 69]],
            [[2, 24, 38, 47, 61], [8, 22, 34, 56, 67], [10, 27, nil, 58, 69], [5, 20, 37, 48, 62], [7, 26, 39, 51, 73]],
            [[8, 27, 41, 60, 75], [13, 18, 44, 47, 61], [2, 25, nil, 59, 68], [7, 29, 35, 53, 65], [3, 30, 38, 56, 63]],
            [[3, 25, 34, 57, 65], [10, 18, 33, 47, 64], [13, 30, nil, 58, 67], [7, 24, 37, 50, 70], [4, 28, 32, 55, 66]],
        ],
        "IMG_2348": [
            [[14, 21, 35, 54, 66], [10, 22, 32, 51, 73], [7, 30, nil, 49, 72], [5, 27, 43, 55, 62], [12, 20, 38, 60, 65]],
            [[12, 30, 39, 59, 69], [13, 16, 40, 46, 62], [11, 25, nil, 56, 74], [15, 27, 36, 54, 63], [3, 28, 37, 48, 65]],
            [[9, 26, 42, 53, 74], [7, 24, 35, 51, 68], [6, 22, nil, 50, 62], [13, 17, 36, 60, 63], [5, 21, 45, 55, 71]],
            [[14, 23, 41, 52, 69], [7, 20, 44, 53, 61], [11, 30, nil, 51, 62], [15, 25, 33, 50, 70], [6, 29, 31, 49, 66]],
            [[3, 26, 42, 52, 62], [11, 21, 33, 50, 65], [5, 24, nil, 46, 74], [1, 20, 39, 56, 71], [14, 23, 41, 51, 67]],
            [[14, 21, 40, 52, 73], [7, 18, 38, 48, 74], [10, 17, nil, 56, 65], [2, 28, 43, 59, 61], [1, 20, 41, 57, 72]],
        ],
        "IMG_3840": [
            [[8, 17, 40, 46, 67], [14, 20, 35, 56, 74], [10, 18, nil, 60, 65], [15, 23, 32, 51, 72], [3, 26, 31, 48, 66]],
            [[5, 20, 37, 53, 69], [7, 26, 44, 47, 70], [15, 27, nil, 46, 65], [14, 19, 39, 51, 68], [1, 21, 38, 48, 71]],
            [[11, 24, 37, 51, 67], [6, 20, 40, 55, 68], [8, 28, nil, 52, 75], [1, 25, 42, 56, 66], [4, 22, 45, 60, 71]],
            [[13, 29, 38, 48, 68], [12, 19, 35, 50, 73], [11, 17, nil, 57, 65], [10, 26, 40, 51, 63], [7, 22, 45, 55, 70]],
            [[14, 19, 32, 55, 67], [3, 30, 42, 50, 68], [12, 25, nil, 54, 65], [4, 16, 35, 58, 72], [13, 18, 31, 57, 69]],
            [[3, 18, 34, 57, 73], [13, 30, 37, 48, 63], [1, 26, nil, 51, 72], [10, 24, 41, 50, 70], [7, 28, 36, 46, 71]],
        ],
        "IMG_3841": [
            [[15, 26, 32, 48, 70], [3, 20, 39, 50, 65], [8, 24, nil, 47, 67], [10, 17, 37, 56, 68], [13, 27, 44, 52, 72]],
            [[7, 27, 41, 60, 68], [6, 24, 38, 48, 67], [5, 25, nil, 50, 71], [3, 23, 42, 57, 70], [11, 22, 35, 46, 66]],
            [[12, 16, 39, 59, 74], [6, 26, 44, 55, 73], [15, 28, nil, 60, 66], [9, 30, 35, 56, 61], [11, 17, 42, 51, 62]],
            [[4, 20, 37, 57, 67], [10, 17, 35, 59, 63], [11, 28, nil, 53, 65], [13, 16, 44, 50, 62], [3, 29, 40, 49, 68]],
            [[8, 19, 44, 56, 75], [1, 16, 43, 58, 61], [15, 17, nil, 48, 62], [13, 29, 33, 53, 71], [3, 22, 41, 54, 74]],
            [[10, 26, 39, 49, 65], [2, 22, 40, 59, 62], [1, 25, nil, 58, 68], [14, 23, 44, 54, 75], [13, 29, 42, 57, 66]],
        ],
    ]

    /// The number in each card's FREE square, also typed in by looking.
    static let cardNumbers: [String: [String]] = [
        "IMG_2347": ["68478", "68728", "68978", "68488", "68738", "68988"],
        "IMG_2348": ["129045", "129295", "129545", "129055", "129305", "129555"],
        "IMG_3840": ["66809", "67059", "67309", "66799", "67049", "67299"],
        "IMG_3841": ["66779", "67029", "67279", "66789", "67039", "67289"],
    ]

    @Test(.enabled(if: printed.keys.allSatisfy { FileManager.default.fileExists(atPath: url($0).path) },
                   "TestPhotos aren't on this computer"),
          arguments: printed.keys.sorted())
    func everyCardIsRead(name: String) throws {
        let image = try Self.uprightPhoto(name)
        let cards = try SheetRecognizer.read(image)
        #expect(cards.map(\.slot) == SheetSlot.all)
        for (card, expected) in zip(cards, Self.printed[name]!) {
            #expect(card.isRead)
            #expect(card.reading.numbers == expected.flatMap { $0 }, "\(name), side \(card.slot.side), card \(card.slot.position)")
        }
        // A number that's left out can be typed in, but a wrong one looks just like a right one,
        // so none are allowed.
        let numbers = cards.map(\.reading.cardNumber)
        #expect(zip(numbers, Self.cardNumbers[name]!).allSatisfy { $0 == nil || $0 == $1 }, "\(numbers)")
        #expect(numbers.compactMap { $0 }.count >= 5)
    }

    /// Rescanning one card of the sheet from a looser crop, as "Adjust crop & rescan" does.
    @Test(.enabled(if: printed.keys.allSatisfy { FileManager.default.fileExists(atPath: url($0).path) },
                   "TestPhotos aren't on this computer"),
          arguments: printed.keys.sorted())
    func eachCardCanBeRescannedAlone(name: String) throws {
        let image = try Self.uprightPhoto(name)
        for (card, expected) in zip(try SheetRecognizer.read(image), Self.printed[name]!) {
            let area = try #require(card.area)
            let width = Double(image.width), height = Double(image.height)
            let crop = CGRect(x: area.minX * width, y: area.minY * height, width: area.width * width, height: area.height * height)
                .insetBy(dx: -0.04 * area.width * width, dy: -0.04 * area.height * height)
            let piece = try #require(image.cropping(to: crop))
            let reading = try SheetRecognizer.readOneCard(piece)
            #expect([nil, Self.cardNumbers[name]![SheetSlot.all.firstIndex(of: card.slot)!]].contains(reading.cardNumber))
            let differing = Cell.all.filter { reading.numbers[$0.index] != expected.flatMap { $0 }[$0.index] }
            let wrong = differing.filter { reading.numbers[$0.index] != nil }
            // Text recognition can still miss a lone digit in one crop. A blank is easy to spot
            // and fill in; a wrong number isn't, so none are allowed.
            #expect(wrong.isEmpty, "\(name), side \(card.slot.side), card \(card.slot.position)")
            #expect(differing.count <= 1, "\(name), side \(card.slot.side), card \(card.slot.position)")
        }
    }

    static func uprightPhoto(_ name: String) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithURL(url(name) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientation = (properties?[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init) ?? .up
        return try #require(BoardRecognizer.uprightImage(image, orientation: orientation, context: CIContext(),
                                                         maxDimension: .greatestFiniteMagnitude))
    }
}
