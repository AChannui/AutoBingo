import CoreGraphics
import CoreImage
import Vision

/// Photo of a card whose squares were already found → the small number printed in its FREE square.
/// `CardNumberReader` decides which text counts.
enum CardNumberRecognizer {
    /// One way of looking at the FREE square. Text recognition can be fully confident about a wrong
    /// digit (6 for 8), but rarely makes the same mistake in pictures cut, sized and shaded
    /// differently, so the looks check each other.
    private struct Look {
        /// How much of the card it takes in, in squares, across the FREE square.
        let squares: Double
        /// How wide the picture is made.
        let pixels: Double
        /// Black and white with more contrast, which opens up the gaps in digits like 6 and 9.
        var boosted = false
    }

    private static let looks = [
        Look(squares: 1.3, pixels: 600), Look(squares: 1.1, pixels: 400), Look(squares: 1.5, pixels: 900),
        Look(squares: 1.1, pixels: 400, boosted: true), Look(squares: 1.5, pixels: 900, boosted: true),
    ]

    /// - Parameter tokens: the card's numbers, positioned in `photo`; they say where the square is.
    static func read(_ tokens: [NumberToken], in photo: CGImage, context: CIContext) -> String? {
        guard let model = GridModel.fit(anchors: BoardGridReader.anchors(in: tokens)) else { return nil }
        return CardNumberReader.agreed(looks.map { look in
            let near = 2 - look.squares / 2, far = 2 + look.squares / 2
            let area = model.photoArea(columns: (near, far), rows: (near, far))
            guard area.width > 0, area.height > 0,
                  let piece = photo.cropping(to: area.pixels(in: photo)),
                  let picture = picture(of: piece, for: look, context: context) else { return nil }
            return CardNumberReader.number(in: texts(in: picture))
        })
    }

    private static func picture(of piece: CGImage, for look: Look, context: CIContext) -> CGImage? {
        var result = CIImage(cgImage: piece).applyingFilter(
            "CILanczosScaleTransform", parameters: [kCIInputScaleKey: look.pixels / Double(piece.width)])
        if look.boosted {
            result = result.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 1.6])
        }
        return context.createCGImage(result, from: result.extent.integral)
    }

    /// A look that fails just finds nothing.
    private static func texts(in image: CGImage) -> [FreeSquareText] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try? VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map {
                FreeSquareText(text: $0.string, x: observation.boundingBox.midX,
                               y: 1 - observation.boundingBox.midY,   // Vision measures from the bottom
                               confidence: Double($0.confidence))
            }
        }
    }
}
