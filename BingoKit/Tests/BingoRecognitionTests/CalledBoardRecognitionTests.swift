import BingoKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import BingoRecognition

/// Every number on a caller's board at its spot. Tall: five columns of 15 (like the tablets).
/// Wide: five rows of 15 (like the stage screen).
func boardNumbers(tall: Bool, origin: (Double, Double) = (0.2, 0.1), letterSpacing: Double = 0.12,
                  stepSpacing: Double = 0.05, skipping skipped: Set<Int> = []) -> [BoxedNumber] {
    BingoColumn.validNumbers.filter { !skipped.contains($0) }.map { n in
        let letter = Double((n - 1) / 15), step = Double((n - 1) % 15)
        let across = origin.0 + (tall ? letter * letterSpacing : step * stepSpacing)
        let down = origin.1 + (tall ? step * stepSpacing : letter * letterSpacing)
        return BoxedNumber(number: n, x: across, y: down, width: 0.03, height: 0.02)
    }
}

@Suite("Finding the caller's board")
struct CalledBoardLayoutTests {
    @Test(arguments: [true, false])
    func findsBoardEitherWayRound(tall: Bool) throws {
        let layout = try #require(CalledBoardLayout.fit(boardNumbers(tall: tall)))
        #expect(layout.found.count == 75)
        #expect(layout.isVertical == tall)
    }

    @Test func ignoresNumbersOnThePlayersCards() throws {
        // A card beside the board repeats some numbers in the wrong places.
        var numbers = boardNumbers(tall: true, origin: (0.05, 0.1), letterSpacing: 0.06, stepSpacing: 0.055)
        for (index, n) in [53, 63, 57, 71, 47, 64, 60, 72, 49, 67].enumerated() {
            numbers.append(BoxedNumber(number: n, x: 0.5 + Double(index % 2) * 0.1, y: 0.2 + Double(index / 2) * 0.1))
        }
        let layout = try #require(CalledBoardLayout.fit(numbers))
        #expect(layout.found.count == 75)
        let box = layout.box(for: 53)
        #expect(abs(box.x - (0.05 + 3 * 0.06)) < 0.001)
        #expect(abs(box.y - (0.1 + 7 * 0.055)) < 0.001)
    }

    @Test func placesNumbersTheTextReaderMissed() throws {
        // Dim numbers are often not read; their spots still come from the pattern.
        let missed = Set(1...30)
        let layout = try #require(CalledBoardLayout.fit(boardNumbers(tall: true, skipping: missed)))
        #expect(layout.found.count == 45)
        let box = layout.box(for: 4)
        #expect(abs(box.x - 0.2) < 0.001)
        #expect(abs(box.y - (0.1 + 3 * 0.05)) < 0.001)
    }

    @Test func placesTheFarEndOfABoardSeenAtAnAngle() throws {
        // The far end of each row is squeezed together. Its last numbers weren't read.
        func seen(_ n: Int) -> (x: Double, y: Double) {
            let letter = Double((n - 1) / 15), step = Double((n - 1) % 15)
            let depth = 1 + step * 0.03
            return (0.1 + step * 0.07 / depth, 0.5 + (letter - 2) * 0.05 / depth)
        }
        let numbers = (1...75).filter { $0 % 15 != 0 }.map {
            BoxedNumber(number: $0, x: seen($0).x, y: seen($0).y)
        }
        let layout = try #require(CalledBoardLayout.fit(numbers))
        #expect(layout.found.count == 70)
        for n in [15, 45, 75] {
            #expect(abs(layout.box(for: n).x - seen(n).x) < 0.003)
            #expect(abs(layout.box(for: n).y - seen(n).y) < 0.003)
        }
    }

    @Test func stageCountAndBall() throws {
        let layout = try #require(CalledBoardLayout.fit(boardNumbers(tall: false, origin: (0.2, 0.5), letterSpacing: 0.05)))
        let ball = BoxedNumber(number: 23, x: 0.2, y: 0.3, width: 0.06, height: 0.05)
        let count = BoxedNumber(number: 6, x: 0.8, y: 0.3, width: 0.03, height: 0.05)
        let label = CGRect(x: 0.75, y: 0.2, width: 0.1, height: 0.05)
        typealias Text = CalledBoardRecognizer.RecognizedText

        let both = Text(numbers: [ball, count], countLabels: [label])
        #expect(CalledBoardRecognizer.stageCount(in: both) == 6)
        #expect(CalledBoardRecognizer.stageBall(in: both, layout: layout) == 23)

        // Part of the count read separately doesn't hide the whole of it.
        let whole = BoxedNumber(number: 17, x: 0.8, y: 0.3, width: 0.05, height: 0.05)
        let part = BoxedNumber(number: 1, x: 0.79, y: 0.3, width: 0.02, height: 0.05)
        #expect(CalledBoardRecognizer.stageCount(in: Text(numbers: [part, whole], countLabels: [label])) == 17)

        // One big number with no "Count" read could be the count itself, so don't call it a ball.
        #expect(CalledBoardRecognizer.stageBall(in: Text(numbers: [count]), layout: layout) == nil)
        var otherSide = ball
        otherSide.x = 0.8
        #expect(CalledBoardRecognizer.stageBall(in: Text(numbers: [ball, otherSide]), layout: layout) == 23)
    }

    @Test func aBingoCardIsNotACallersBoard() {
        let card = sampleCard.enumerated().flatMap { row, numbers in
            numbers.enumerated().compactMap { column, n in
                n.map { BoxedNumber(number: $0, x: 0.2 + Double(column) * 0.12, y: 0.2 + Double(row) * 0.12) }
            }
        }
        #expect(CalledBoardLayout.fit(card) == nil)
    }

    @Test func tooFewNumbersIsNotABoard() {
        #expect(CalledBoardLayout.fit(Array(boardNumbers(tall: true).prefix(10))) == nil)
    }
}

@Suite("Telling lit numbers from dim ones")
struct CalledBoardClassifierTests {
    @Test func splitsBrightFromDim() {
        var brightness: [Int: Double] = [:]
        for n in 1...75 { brightness[n] = 0.3 + Double(n % 7) * 0.02 }   // dim, a little uneven
        for n in [2, 17, 33, 48, 64, 75] { brightness[n] = 0.85 + Double(n % 3) * 0.02 }
        let result = CalledBoardClassifier.classify(brightness)
        #expect(result.called == [2, 17, 33, 48, 64, 75])
        #expect(result.uncertain.isEmpty)
        #expect(result.separation > 3)
    }

    @Test func borderlineNumbersAreFlagged() {
        var brightness: [Int: Double] = [:]
        for n in 1...75 { brightness[n] = 0.3 }
        for n in [5, 6, 7] { brightness[n] = 0.9 }
        brightness[8] = 0.62   // right between the two groups
        let result = CalledBoardClassifier.classify(brightness)
        #expect(result.uncertain.contains(8))
        #expect(result.called.isSuperset(of: [5, 6, 7]))
    }

    /// Uneven stage light: dim numbers go from 0.52 at one end of the board to 0.74 at the other.
    static func unevenLight(_ n: Int) -> Double {
        0.52 + Double((n - 1) % 15) * 0.015 + Double((n - 1) / 15) * 0.002 + Double(n * 7 % 5) * 0.003
    }

    @Test func blankBoardHasNothingLit() {
        let brightness = Dictionary(uniqueKeysWithValues: (1...75).map { ($0, Self.unevenLight($0)) })
        let result = CalledBoardClassifier.classify(brightness)
        #expect(result.called.isEmpty)
        #expect(result.uncertain.isEmpty)
        #expect(result.isClear)
    }

    @Test(arguments: [[1], [1, 75], [16, 23, 43]])
    func fewLitNumbersStandOutFromUnevenLight(lit: [Int]) {
        // Lit numbers at the dark end are no brighter than dim ones at the bright end.
        var brightness = Dictionary(uniqueKeysWithValues: (1...75).map { ($0, Self.unevenLight($0)) })
        for n in lit { brightness[n]! += 0.15 }
        let result = CalledBoardClassifier.classify(brightness)
        #expect(result.called == Set(lit))
        #expect(result.isClear)
    }

    @Test func spotlitDimNumberIsNotLit() {
        var brightness: [Int: Double] = [:], contrast: [Int: Double] = [:]
        for n in 1...75 { (brightness[n], contrast[n]) = (0.5, 0.08) }
        for n in [3, 5, 61] { (brightness[n], contrast[n]) = (0.86, 0.44) }
        (brightness[49], contrast[49]) = (0.75, 0.08)   // a spotlight brightens what's behind it too
        #expect(CalledBoardClassifier.classify(brightness, contrast: contrast).called == [3, 5, 61])
    }

    @Test func shownCount() {
        #expect(CalledBoardRecognizer.shownCount(in: "BALLS CALLED: 16") == 16)
        #expect(CalledBoardRecognizer.shownCount(in: "Numbers called 7") == 7)
        #expect(CalledBoardRecognizer.shownCount(in: "CARDS IN PLAY: 24") == nil)
        #expect(CalledBoardRecognizer.shownCount(in: "BALLS CALLED:") == nil)
    }
}

/// Uses the async `recognize`, which runs Vision on its own queue: blocking the test runner's
/// shared threads with several Vision reads at once can starve Vision of the threads it needs.
@Suite("Vision recognition of the caller's board")
struct CalledBoardRecognitionTests {
    static let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    static let grey = CGColor(red: 0.42, green: 0.42, blue: 0.45, alpha: 1)
    static let red = CGColor(red: 0.95, green: 0.25, blue: 0.15, alpha: 1)
    static let green = CGColor(red: 0.35, green: 0.95, blue: 0.2, alpha: 1)

    /// A dark board with every number: `called` in white, `latest` in green, `needed` in red
    /// (the tablets' "1 away" colour — not called), the rest grey.
    static func renderBoard(tall: Bool, called: Set<Int>, latest: Int?, needed: Int?,
                            extraText: [(String, CGFloat, CGFloat)] = []) -> CGImage {
        let width = tall ? 900 : 1600, height = tall ? 1500 : 700
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        func text(_ string: String, size: CGFloat, centerX: CGFloat, centerY: CGFloat, color: CGColor) {
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ]))
            let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
            context.textPosition = CGPoint(x: centerX - lineWidth / 2, y: centerY - size * 0.35)
            CTLineDraw(line, context)
        }

        for n in BingoColumn.validNumbers {
            let letter = CGFloat((n - 1) / 15), step = CGFloat((n - 1) % 15)
            // CoreGraphics y goes up, so count down from the top.
            let x = tall ? 120 + letter * 110 : 160 + step * 95
            let y = tall ? CGFloat(height) - 120 - step * 88 : CGFloat(height) - 150 - letter * 110
            let color = n == latest ? green : n == needed ? red : called.contains(n) ? white : grey
            text("\(n)", size: 46, centerX: x, centerY: y, color: color)
        }
        for (string, x, y) in extraText {
            text(string, size: 40, centerX: x, centerY: y, color: white)
        }
        return context.makeImage()!
    }

    static let called: Set<Int> = [3, 7, 14, 17, 20, 24, 47, 56, 59, 63, 68, 71, 72, 73]

    @Test(arguments: [true, false])
    func readsLitNumbers(tall: Bool) async throws {
        let image = Self.renderBoard(tall: tall, called: Self.called, latest: 49, needed: 54)
        let reading = try #require(try await CalledBoardRecognizer.recognize(image))
        #expect(reading.called == Self.called.union([49]), "Green latest call counts; red '1 away' number doesn't")
        #expect(reading.latest == 49)
        #expect(reading.isVertical == tall)
        #expect(reading.isClear)
    }

    @Test func readsBallsCalledCount() async throws {
        let image = Self.renderBoard(tall: true, called: Self.called, latest: nil, needed: nil,
                                     extraText: [("BALLS CALLED: 14", 700, 300)])
        let reading = try #require(try await CalledBoardRecognizer.recognize(image))
        #expect(reading.shownCount == 14)
        #expect(reading.called == Self.called)
        #expect(reading.latest == nil)
    }

    @Test func ballCountsUnlessTheScreenDisagrees() async throws {
        let image = Self.renderBoard(tall: false, called: Self.called, latest: nil, needed: nil)
        var reading = try #require(try await CalledBoardRecognizer.recognize(image))
        #expect(reading.calledIncludingBall == Self.called)
        reading.unlitBall = 23
        #expect(reading.calledIncludingBall == Self.called.union([23]))
        reading.shownCount = Self.called.count + 1
        #expect(reading.calledIncludingBall == Self.called.union([23]))
        reading.shownCount = Self.called.count
        #expect(reading.calledIncludingBall == Self.called)
    }

    @Test func aCardPhotoIsNotABoard() async throws {
        #expect(try await CalledBoardRecognizer.recognize(BoardVisionTests.renderCard()) == nil)
    }
}

/// Real photos of the stage screen from a cruise, from a blank board to 38 numbers called.
/// They show other passengers, so they aren't in git: these tests are skipped without them.
@Suite("Real photos of the caller's board", .serialized)
struct CalledBoardPhotoTests {
    static let tenCalled: Set<Int> = [1, 16, 21, 23, 29, 31, 43, 45, 63, 74]
    static let elevenCalled: Set<Int> = [5, 6, 9, 10, 12, 13, 61, 62, 66, 68, 72]
    static let thirtySevenCalled: Set<Int> = [
        3, 5, 6, 8, 11, 13, 16, 18, 25, 26, 27, 28, 29, 34, 37, 38, 41, 45, 46, 48, 49, 51, 53, 54, 55, 56,
        58, 59, 60, 61, 62, 63, 68, 69, 70, 71, 72,
    ]

    /// What's lit in each photo, found by looking at it.
    static let lit: [String: Set<Int>] = [
        "IMG_0007": [],
        "IMG_0008": [16, 23, 43],
        "IMG_0009": tenCalled,
        "IMG_0010": tenCalled,
        "IMG_0012": tenCalled,
        "IMG_0013": elevenCalled,
        "IMG_0014": elevenCalled.union([3, 67]),
        "IMG_0015": [19, 74],
        "IMG_0016": [19, 74],
        "IMG_0017": [19, 26, 47, 53, 74],
        "IMG_0018": [15, 19, 20, 23, 26, 47, 48, 50, 51, 53, 54, 55, 58, 67, 69, 74],
        "IMG_0019": thirtySevenCalled.union([23]),
        "IMG_0020": thirtySevenCalled,
    ]

    static var available: [String] {
        lit.keys.sorted().filter { FileManager.default.fileExists(atPath: SheetPhotoTests.url($0).path) }
    }

    @Test(.enabled(if: !available.isEmpty), arguments: available)
    func readsExactlyTheLitNumbers(name: String) async throws {
        let source = try #require(CGImageSourceCreateWithURL(SheetPhotoTests.url(name) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let reading = try #require(try await CalledBoardRecognizer.recognize(image))
        #expect(reading.called == Self.lit[name])
        #expect(reading.isClear)
    }
}
