import BingoKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO

/// One card read from a photo of a sheet.
public struct SheetCard: Hashable, Sendable {
    public var slot: SheetSlot
    public var reading: BoardReading
    /// Where the card is in the upright photo; nil if it wasn't found.
    public var area: PhotoArea?

    public init(slot: SheetSlot, reading: BoardReading, area: PhotoArea?) {
        self.slot = slot
        self.reading = reading
        self.area = area
    }

    /// Fewer numbers than this in the right columns means the card wasn't really read.
    public static let minimumNumbers = 12
    public var isRead: Bool { reading.quality >= Self.minimumNumbers }
}

/// Photo of six bingo cards (two columns of three) → six readings.
///
/// The whole photo is read once to find the cards, then each card is cut out of the
/// full-size photo and read again on its own, where its numbers are much bigger.
public enum SheetRecognizer {
    /// Always returns all six slots in order; check `isRead` for ones that didn't work.
    public static func read(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) throws -> [SheetCard] {
        let context = CIContext()
        guard let fullSize = BoardRecognizer.uprightImage(image, orientation: orientation, context: context,
                                                          maxDimension: .greatestFiniteMagnitude),
              let overview = BoardRecognizer.uprightImage(fullSize, orientation: .up, context: context)
        else { return SheetSlot.all.map { SheetCard(slot: $0, reading: .empty, area: nil) } }

        let found = SheetReader.partition(try BoardRecognizer.tokens(in: overview))
        return SheetSlot.all.map { slot in
            guard let card = found.first(where: { $0.slot == slot }) else {
                return SheetCard(slot: slot, reading: .empty, area: nil)
            }
            return SheetCard(slot: slot, reading: readCard(card, in: fullSize), area: card.area)
        }
    }

    /// Reads a photo of one card, looking as hard as `read` does for each card of a sheet. Used to
    /// rescan one card after its crop was adjusted.
    public static func readOneCard(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) throws -> BoardReading {
        let context = CIContext()
        guard let upright = BoardRecognizer.uprightImage(image, orientation: orientation, context: context) else {
            return .empty
        }
        let plain = try BoardRecognizer.read(upright)
        if plain.quality >= 24 && plain.uncertainCells.isEmpty { return plain }

        let tokens = try BoardRecognizer.tokens(in: upright)
        let area = SheetReader.cardArea(tokens) ?? PhotoArea(minX: 0, minY: 0, maxX: 1, maxY: 1)
        let close = readCard(SheetCardTokens(slot: SheetSlot(side: 0, position: 0), tokens: tokens, area: area), in: upright)
        return close.quality >= plain.quality ? close : plain
    }

    /// Same as `readOneCard`, but off the main thread so the UI stays responsive.
    public static func recognizeOneCard(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> BoardReading {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try readOneCard(image, orientation: orientation) })
            }
        }
    }

    /// Parts of a card to look at, as top and bottom fractions of its area. Text recognition
    /// sometimes skips a number or a whole row, and usually finds it in a differently cut
    /// picture, so cards with empty squares are read again in closer and closer pieces.
    private static let passes: [[(top: Double, bottom: Double)]] = [
        [(0, 1)],
        [(0, 0.62), (0.38, 1)],
        [(0, 0.3), (0.17, 0.48), (0.35, 0.65), (0.52, 0.83), (0.7, 1)],
    ]

    private static func readCard(_ card: SheetCardTokens, in photo: CGImage) -> BoardReading {
        // Every look at the card is kept in whole-photo positions, so they can be combined.
        var looks = [card.tokens]
        var reading = BoardReading.empty
        for pass in passes {
            for part in pass {
                var area = card.area
                area.minY = card.area.minY + part.top * card.area.height
                area.maxY = card.area.minY + part.bottom * card.area.height
                looks.append(tokens(in: area, of: photo))
            }
            reading = BoardGridReader.read(SheetReader.combine(looks, cardArea: card.area))
            if reading.quality >= 24 { return reading }
        }

        // Still a few empty squares: look at just the rows and columns they're in.
        for strip in strips {
            let soFar = SheetReader.combine(looks, cardArea: card.area)
            for area in SheetReader.strips(strip, throughEmptySquaresOf: reading, tokens: soFar) {
                looks.append(tokens(in: area, of: photo))
            }
            reading = BoardGridReader.read(SheetReader.combine(looks, cardArea: card.area))
            if reading.quality >= 24 { break }
        }
        return reading
    }

    private static let strips: [SheetReader.Strip] = [.row(0.5), .column(0.5), .row(0.6), .column(0.65)]

    /// The numbers in one part of the photo, in whole-photo positions. A look that fails just
    /// finds nothing, so the other looks still count.
    private static func tokens(in area: PhotoArea, of photo: CGImage) -> [NumberToken] {
        guard let piece = photo.cropping(to: area.pixels(in: photo)),
              let tokens = try? BoardRecognizer.tokens(in: piece) else { return [] }
        return tokens.map { $0.moved(outOf: area) }
    }

    /// Same as `read`, but off the main thread so the UI stays responsive.
    public static func recognize(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> [SheetCard] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try read(image, orientation: orientation) })
            }
        }
    }
}

private extension NumberToken {
    /// Converts a position inside a cut-out piece back to a position in the whole photo.
    func moved(outOf area: PhotoArea) -> NumberToken {
        var copy = self
        copy.x = area.minX + x * area.width
        copy.y = area.minY + y * area.height
        copy.height = height.map { $0 * area.height }
        return copy
    }
}

private extension PhotoArea {
    func pixels(in image: CGImage) -> CGRect {
        let width = Double(image.width), height = Double(image.height)
        return CGRect(x: minX * width, y: minY * height, width: self.width * width, height: self.height * height).integral
    }
}
