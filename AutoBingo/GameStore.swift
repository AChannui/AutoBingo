import BingoKit
import BingoRecognition
import Foundation
import Observation
import UIKit

/// Holds the current game for the whole app and saves it to the phone after every change,
/// so nothing is lost if the app is closed mid-game.
@MainActor
@Observable
final class GameStore {
    var game: BingoGame {
        didSet { save() }
    }

    /// Patterns the person saved to reuse in later games. Kept in their own file, apart from the
    /// game, so starting over or clearing the game never loses them.
    var savedPatterns: SavedPatternList {
        didSet { savePatterns() }
    }

    /// Finished games with their names and notes. Also kept in their own file.
    var pastGames: PastGameList {
        didSet { savePastGames() }
    }

        /// Whether a game is under way: started from New game and not ended yet. A paused game is
    /// still in progress, so the home screen offers Resume. Kept in UserDefaults, as it's only a
    /// screen choice and not part of the game itself.
    var gameInProgress: Bool {
        didSet { UserDefaults.standard.set(gameInProgress, forKey: Self.inProgressKey) }
    }

    private static let inProgressKey = "gameInProgress"

    private let fileURL: URL
    private let patternsURL: URL
    private let pastGamesURL: URL
    private let uncheckedURL: URL

    init(
        fileURL: URL = URL.documentsDirectory.appending(path: "current-game.json"),
        patternsURL: URL = URL.documentsDirectory.appending(path: "saved-patterns.json"),
        pastGamesURL: URL = URL.documentsDirectory.appending(path: "past-games.json"),
        uncheckedURL: URL = URL.documentsDirectory.appending(path: "unchecked-squares.json")
    ) {
        self.fileURL = fileURL
        self.patternsURL = patternsURL
        self.pastGamesURL = pastGamesURL
        self.uncheckedURL = uncheckedURL
        if let data = try? Data(contentsOf: pastGamesURL),
           let saved = try? JSONDecoder().decode(PastGameList.self, from: data) {
            pastGames = saved
        } else {
            pastGames = PastGameList()
        }
        if let data = try? Data(contentsOf: patternsURL),
           let saved = try? JSONDecoder().decode(SavedPatternList.self, from: data) {
            savedPatterns = saved
        } else {
            savedPatterns = SavedPatternList()
        }
        let loadedGame: BingoGame
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(BingoGame.self, from: data) {
            loadedGame = saved
        } else {
            loadedGame = BingoGame()
        }
        game = loadedGame
        if let data = try? Data(contentsOf: uncheckedURL),
           let saved = try? JSONDecoder().decode(UncheckedSquares.self, from: data) {
            uncertainCells = saved.pruned(to: loadedGame.boards.map(\.id)).cells
        } else {
            uncertainCells = [:]
        }
        // A game with calls from before this flag existed counts as in progress.
        gameInProgress = UserDefaults.standard.bool(forKey: Self.inProgressKey) || !loadedGame.calls.isEmpty
    }

    /// Starts a game from the New game screen. Any game still going is finished first, so it's
    /// kept in Past games.
    func startGame(boardIDs: [UUID], rule: WinningRule, freeCenter: Bool) {
        if PastGame(finishing: game) != nil {
            finishGame(keepActiveBoards: false)
        } else {
            game.startNewGame(keepActiveBoards: false)
        }
        undoneCalls = []
        game.setActiveBoards(boardIDs)
        game.rule = rule
        game.freeCenter = freeCenter
        gameInProgress = true
    }

    /// Ends the game from the play or home screen: it goes to Past games, and the boards stay
    /// picked for next time.
    func endGame() {
        finishGame(keepActiveBoards: true)
        gameInProgress = false
    }

    /// How many squares on a board need a look before it's played: ones the scanner wasn't sure
    /// about and ones with a missing, repeated or out-of-column number. An empty board counts as one.
    func reviewCount(for board: BingoBoard) -> Int {
        if board.isEmpty { return 1 }
        return board.squaresToReview(unchecked: uncertainCells[board.id] ?? []).count
    }

    /// The boards in a group that need a look, for the group's "needs review" badge.
    func boardsNeedingReview(in group: BoardGroup) -> [BingoBoard] {
        game.boards(in: group).filter { reviewCount(for: $0) > 0 && !scanningBoardIDs.contains($0.id) }
    }

    /// Ends the current game: records it in `pastGames` (if any numbers were called) and starts a
    /// new one. Pausing a game must not call this, as a paused game is still the current one.
    func finishGame(keepActiveBoards: Bool) {
        if let record = PastGame(finishing: game) { pastGames.add(record) }
        game.startNewGame(keepActiveBoards: keepActiveBoards)
        callFeedback = nil
        undoneCalls = []
    }

    /// Calls taken back with Undo, most recent last, so Redo can put them back. Cleared when a new
    /// number is called or the game changes, like redo in any app. Kept only while the app is open.
    private(set) var undoneCalls: [Int] = []

    /// The message shown under the call box after a call is applied (not saved to disk).
    var callFeedback: CallFeedback?

    /// The last photo of the bingo screen, so it can be re-cropped without retaking it.
    /// Kept only while the app is open — each call is a new photo, so older ones aren't useful.
    var lastCallPhoto: CroppedPhoto?

    /// Why this number can't be called under the game's rule, or nil if its column is in play.
    func notAllowedMessage(for number: Int) -> String? {
        guard let column = BingoColumn(number: number), !game.isCallable(number) else { return nil }
        return "\(BingoColumn.label(for: number)) not allowed: \(column.letter) isn't used this game"
    }

    /// Applies a call — typed or read from a photo — and sets a message saying what happened.
    @discardableResult
    func applyCall(_ number: Int) -> BingoGame.CallResult {
        let label = BingoColumn.label(for: number)
        let result = game.call(number)
        switch result {
        case .added:
            undoneCalls = []
            let hits = game.boardsHit(by: number).map(\.name)
            if hits.isEmpty {
                // On a card, but only on squares left blank because this rule can't use them.
                let isOnABlank = !game.boards(containing: number).isEmpty
                callFeedback = CallFeedback(
                    message: isOnABlank ? "Miss: \(label) isn't on a square you need" : "Miss: \(label) isn't on your cards",
                    kind: .miss)
            } else {
                // More than three names don't fit on the line.
                let cards = hits.count > 3 ? "\(hits.count) cards" : hits.formatted(.list(type: .and))
                callFeedback = CallFeedback(message: "Hit! \(label) is on \(cards)", kind: .hit)
            }
        case .duplicate:
            callFeedback = CallFeedback(message: "\(label) was already called", kind: .warning)
        case .invalid:
            callFeedback = CallFeedback(message: "That isn't a valid bingo number", kind: .warning)
        case .notAllowed:
            callFeedback = CallFeedback(message: notAllowedMessage(for: number) ?? "Not allowed", kind: .warning)
        }
        return result
    }

    /// Makes the called numbers exactly what a photo of the caller's board showed,
    /// adding and removing as needed, and says what changed.
    func replaceCalls(with numbers: Set<Int>, latest: Int?) {
        let before = game.calledNumbers
        game.replaceCalls(with: numbers, latest: latest)
        undoneCalls = []
        let added = numbers.subtracting(before).count
        let removed = before.subtracting(numbers).count
        var parts: [String] = []
        if added > 0 { parts.append("\(added) added") }
        if removed > 0 { parts.append("\(removed) removed") }
        callFeedback = CallFeedback(
            message: "Updated from photo — \(numbers.count) called" + (parts.isEmpty ? ", no changes" : " (\(parts.joined(separator: ", ")))"),
            kind: .info
        )
    }

    func undoLastCall() {
        if let undone = game.undoLastCall() {
            undoneCalls.append(undone)
            callFeedback = CallFeedback(message: "Removed \(BingoColumn.label(for: undone))", kind: .info)
        }
    }

    /// Puts back the last call that Undo took away.
    func redoLastCall() {
        while let number = undoneCalls.popLast() {
            // Skip a number called again some other way since it was undone.
            if game.call(number) == .added {
                callFeedback = CallFeedback(message: "Put back \(BingoColumn.label(for: number))", kind: .info)
                return
            }
        }
    }

    // MARK: Adding boards from photos

    /// Boards whose photo is still being read (shown as "Reading…" in the board list).
    private(set) var scanningBoardIDs: Set<UUID> = []

    /// Squares the scanner wasn't sure about, per board, so the editor can highlight them
    /// even for boards scanned in bulk. Cleared as the person checks each square, and kept in
    /// their own file so cards still say they need a look after the app restarts.
    var uncertainCells: [UUID: Set<Cell>] {
        didSet { saveUncheckedSquares() }
    }

    /// Saves a new board for each photo right away and reads the numbers in the background,
    /// so a whole stack of cards can be added at once. New boards are saved but not in play.
    /// If a group is given, the new boards are added to it too.
    func addBoards(from photos: [CroppedPhoto], toGroup groupID: UUID? = nil) {
        for photo in photos {
            let board = BingoBoard(name: game.nextBoardName())
            game.addBoard(board)
            if let groupID { game.setBoard(board.id, inGroup: groupID, true) }
            BoardPhotoStore.save(photo, for: board.id)
            scanningBoardIDs.insert(board.id)
            // One at a time, in order: reading a card is heavy, and a stack of 20 at once would stall the phone.
            let previous = lastScan
            lastScan = Task {
                await previous?.value
                await read(photo, into: board.id)
            }
        }
    }

    /// Saves the cards picked from a photo of a sheet: one board per card, and one new group for
    /// each column of cards. Like other scanned boards, they're saved but not in play.
    func addSheet(_ columns: [[ScannedCard]]) {
        let boardIDs = game.addGroupedBoards(columns.map { $0.map(\.reading.numbers) },
                                             cardNumbers: columns.map { $0.map(\.reading.cardNumber) })
        for (id, card) in zip(boardIDs.joined(), columns.joined()) {
            if !card.reading.uncertainCells.isEmpty { uncertainCells[id] = card.reading.uncertainCells }
            BoardPhotoStore.save(card.photo, for: id)
        }
    }

    private var lastScan: Task<Void, Never>?

    private func read(_ photo: CroppedPhoto, into boardID: UUID) async {
        defer { scanningBoardIDs.remove(boardID) }
        let image = photo.image
        guard let cgImage = image.cgImageForVision,
              let reading = try? await BoardRecognizer.recognize(cgImage, orientation: image.visionOrientation,
                                                                   readsCardNumber: CardNumberSetting.isOn),
              let index = game.boards.firstIndex(where: { $0.id == boardID })  // may have been deleted meanwhile
        else { return }
        game.boards[index].replaceNumbers(with: reading.numbers)
        game.boards[index].setCardNumber(reading.cardNumber)
        uncertainCells[boardID] = reading.uncertainCells
    }

    /// Whether archiving these cards would take any out of a game that's still going, so the
    /// screen can ask first.
    func archivingAffectsGame(_ boardIDs: [UUID]) -> Bool {
        gameInProgress && boardIDs.contains(where: game.isActive)
    }

    /// Deletes a saved board and its photo.
    func removeBoard(id: UUID) {
        removeBoards(ids: [id])
    }

    /// Deletes several saved boards and their photos at once.
    func removeBoards(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        game.boards.removeAll { ids.contains($0.id) }
        for id in ids { uncertainCells[id] = nil }
        BoardPhotoStore.removePhotos(except: game.boards.map(\.id))
    }

    private func save() {
        do {
            try JSONEncoder().encode(game).write(to: fileURL, options: .atomic)
        } catch {
            print("Couldn't save game: \(error)")
        }
    }

    private func saveUncheckedSquares() {
        do {
            let squares = UncheckedSquares(cells: uncertainCells).pruned(to: game.boards.map(\.id))
            try JSONEncoder().encode(squares).write(to: uncheckedURL, options: .atomic)
        } catch {
            print("Couldn't save unchecked squares: \(error)")
        }
    }

    private func savePatterns() {
        do {
            try JSONEncoder().encode(savedPatterns).write(to: patternsURL, options: .atomic)
        } catch {
            print("Couldn't save patterns: \(error)")
        }
    }

    private func savePastGames() {
        do {
            try JSONEncoder().encode(pastGames).write(to: pastGamesURL, options: .atomic)
        } catch {
            print("Couldn't save past games: \(error)")
        }
    }
}

/// One card read from a photo of a sheet, with its own piece of the photo.
struct ScannedCard {
    var reading: BoardReading
    var photo: CroppedPhoto
}

struct CallFeedback: Equatable {
    enum Kind {
        /// The number is on a square that can help win, on at least one card in play.
        case hit
        /// The number was called but doesn't help any card in play.
        case miss
        case info
        case warning
    }

    let message: String
    let kind: Kind
    var isWarning: Bool { kind == .warning }
}

extension GameStore {
    /// A store pre-filled with sample boards, for SwiftUI previews.
    static var preview: GameStore {
        let store = GameStore(fileURL: URL.temporaryDirectory.appending(path: "preview-game.json"),
                              patternsURL: URL.temporaryDirectory.appending(path: "preview-patterns.json"),
                              pastGamesURL: URL.temporaryDirectory.appending(path: "preview-past-games.json"),
                              uncheckedURL: URL.temporaryDirectory.appending(path: "preview-unchecked-squares.json"))
        var boards: [BingoBoard] = []
        for index in 0..<5 {
            var board = BingoBoard(name: "Board \(index + 1)")
            for cell in Cell.all where !cell.isCenter {
                board[cell] = cell.column * 15 + ((cell.row * 3 + index * 2) % 15) + 1
            }
            board.setCardNumber("\(68478 + index * 250)")
            boards.append(board)
        }
        store.game = BingoGame(boards: boards, activeBoardIDs: boards.prefix(3).map(\.id),
                               calls: [1, 16, 47, 61, 9, 22])
        // One group ready to play and one with a card to check, to show both badges.
        store.game.addGroup(name: "Sheet 1 left", boardIDs: boards.prefix(3).map(\.id))
        store.game.addGroup(name: "Sheet 1 right", boardIDs: boards.suffix(2).map(\.id))
        store.uncertainCells = [boards[4].id: [Cell(0, 1), Cell(3, 4)]]
        store.savedPatterns = SavedPatternList()
        store.savedPatterns.save(WinningRule(
            name: "Anchor",
            pattern: .shape(PatternShape(rows: ["..X..", "..X..", "..X..", "X.X.X", ".XXX."]),
                            placement: .exactlyAsDrawn, orientation: .fixed)
        ))
        let now = Date()
        store.pastGames = PastGameList(games: [
            PastGame(name: "Mega jackpot night", notes: "Sat near the front on deck 4. Board 2 was one away!",
                     startedAt: now.addingTimeInterval(-4000), endedAt: now.addingTimeInterval(-1500),
                     boards: Array(boards.prefix(3)), groupNames: ["Sheet 1 left"],
                     calls: [1, 16, 31, 46, 61, 9, 22, 34, 52, 70], rule: .fiveInARow),
            PastGame(startedAt: now.addingTimeInterval(-90000), endedAt: now.addingTimeInterval(-88000),
                     boards: Array(boards.suffix(2)), calls: [3, 18, 40, 55], rule: .blackout),
        ])
        return store
    }
}
