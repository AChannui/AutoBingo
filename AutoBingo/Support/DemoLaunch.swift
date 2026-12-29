import BingoKit
import BingoRecognition
import UIKit

/// Debug-only launch switches so the photo flows can be checked from the command line
/// (see `./dev.sh demo-call` and `./dev.sh demo-board`). Always nil in release builds.
@MainActor
enum DemoLaunch {
    /// `-demoCallImage /path.png` — open "Confirm call" with this photo.
    static var callImage: UIImage? { image(forKey: "demoCallImage") }

    /// `-demoBoardImage /path.jpg` — open Board 1's editor and scan this photo.
    static var boardImage: UIImage? { image(forKey: "demoBoardImage") }

    /// `-demoCropImage /path.jpg` — open the crop screen with this photo.
    static var cropImage: UIImage? { image(forKey: "demoCropImage") }

    /// `-demoBulkBoardImages "/a.jpg|/b.jpg"` — add a board for each photo, as if picked together.
    static var bulkBoardImages: [UIImage] {
        #if DEBUG
        if let paths = UserDefaults.standard.string(forKey: "demoBulkBoardImages") {
            return paths.split(separator: "|").compactMap { UIImage(contentsOfFile: String($0)) }
        }
        #endif
        return []
    }

    /// `-demoSheetImage /path.jpg` — read this photo of a sheet of 6 and open "Check the cards".
    static var sheetImage: UIImage? { image(forKey: "demoSheetImage") }

    /// `-demoSheetFix "1,0"` — with `-demoSheetImage`, also open "Fix" for that card
    /// (side 0–1, then position 0–2).
    static var sheetCardToFix: SheetSlot? {
        #if DEBUG
        let parts = UserDefaults.standard.string(forKey: "demoSheetFix")?.split(separator: ",").compactMap { Int($0) } ?? []
        if parts.count == 2 { return SheetSlot(side: parts[0], position: parts[1]) }
        #endif
        return nil
    }

    /// `-demoPastGames list` or `detail` — open Past games, or its first game, with sample games
    /// (nothing saved on the phone is touched).
    static var pastGames: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "demoPastGames")
        #else
        return nil
        #endif
    }

    /// `-demoScreen home|play|newGame|cards|archived|patterns|pastGames|keypad` — open that screen, for screenshots.
    /// Add `-demoPastGames list` to use the sample data; this switch then picks the screen.
    static var screen: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "demoScreen")
        #else
        return nil
        #endif
    }

    /// `-demoRule "Letter X"` or `-demoRule B,O` — with `-demoPastGames`, play the sample game with
    /// that cruise pattern, or with any one of those columns.
    static var rule: WinningRule? {
        #if DEBUG
        guard let text = UserDefaults.standard.string(forKey: "demoRule") else { return nil }
        if let pattern = SavedPattern.cruiseLibrary.first(where: { $0.rule.name == text }) { return pattern.rule }
        let columns = text.split(separator: ",").compactMap { $0.first.flatMap(BingoColumn.init(letter:)) }
        return columns.isEmpty ? nil : WinningRule(name: "Columns", pattern: .columns(Set(columns)))
        #else
        return nil
        #endif
    }

    private static var usedSheetImage = false

    /// Hands out the demo sheet photo once.
    static func takeSheetImage() -> UIImage? {
        guard !usedSheetImage, let image = sheetImage else { return nil }
        usedSheetImage = true
        return image
    }

    private static var usedBoardImage = false
    private static var usedBulkImages = false

    /// Hands out the bulk demo photos once.
    static func takeBulkBoardImages() -> [UIImage] {
        guard !usedBulkImages else { return [] }
        usedBulkImages = true
        return bulkBoardImages
    }
    private static var openedDemoBoard = false
    private static var usedCropImage = false

    /// Hands out the demo crop photo once.
    static func takeCropImage() -> UIImage? {
        guard !usedCropImage, let image = cropImage else { return nil }
        usedCropImage = true
        return image
    }

    /// True only the first time it's asked during a `-demoBoardImage` launch, so the
    /// Boards sheet jumps into Board 1 once instead of every time it's opened.
    static func shouldOpenDemoBoard() -> Bool {
        guard !openedDemoBoard, boardImage != nil else { return false }
        openedDemoBoard = true
        return true
    }

    /// Hands out the demo board photo once, so it isn't rescanned every time the editor appears.
    static func takeBoardImage() -> UIImage? {
        guard !usedBoardImage, let image = boardImage else { return nil }
        usedBoardImage = true
        return image
    }

    private static func image(forKey key: String) -> UIImage? {
        #if DEBUG
        if let path = UserDefaults.standard.string(forKey: key) {
            return UIImage(contentsOfFile: path)
        }
        #endif
        return nil
    }
}
