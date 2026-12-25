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

    private let fileURL: URL
    private let patternsURL: URL
    private let pastGamesURL: URL

    init(
        fileURL: URL = URL.documentsDirectory.appending(path: "current-game.json"),
        patternsURL: URL = URL.documentsDirectory.appending(path: "saved-patterns.json"),
        pastGamesURL: URL = URL.documentsDirectory.appending(path: "past-games.json")
    ) {
        self.fileURL = fileURL
        self.patternsURL = patternsURL
        self.pastGamesURL = pastGamesURL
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
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(BingoGame.self, from: data) {
            game = saved
        } else {
            game = BingoGame()
        }
    }

    /// Ends the current game: records it in `pastGames` (if any numbers were called) and starts a
    /// new one. Pausing a game must not call this, as a paused game is still the current one.
    func finishGame(keepActiveBoards: Bool) {
        if let record = PastGame(finishing: game) { pastGames.add(record) }
        game.startNewGame(keepActiveBoards: keepActiveBoards)
        callFeedback = nil
    }

    /// The message shown under the call box after a call is applied (not saved to disk).
    var callFeedback: CallFeedback?

    /// The last photo of the bingo screen, so it can be re-cropped without retaking it.
    /// Kept only while the app is open — each call is a new photo, so older ones aren't useful.
    var lastCallPhoto: CroppedPhoto?

    /// Applies a call — typed or read from a photo — and sets a message saying what happened.
    @discardableResult
    func applyCall(_ number: Int) -> BingoGame.CallResult {
        let label = BingoColumn.label(for: number)
        let result = game.call(number)
        switch result {
        case .added:
            let hits = game.boards(containing: number).map(\.name)
            callFeedback = CallFeedback(
                message: hits.isEmpty ? "\(label) — not on your boards" : "\(label) — on \(hits.joined(separator: ", "))",
                isWarning: false
            )
        case .duplicate:
            callFeedback = CallFeedback(message: "\(label) was already called", isWarning: true)
        case .invalid:
            callFeedback = CallFeedback(message: "That isn't a valid bingo number", isWarning: true)
        }
        return result
    }

    /// Makes the called numbers exactly what a photo of the caller's board showed,
    /// adding and removing as needed, and says what changed.
    func replaceCalls(with numbers: Set<Int>, latest: Int?) {
        let before = game.calledNumbers
        game.replaceCalls(with: numbers, latest: latest)
        let added = numbers.subtracting(before).count
        let removed = before.subtracting(numbers).count
        var parts: [String] = []
        if added > 0 { parts.append("\(added) added") }
        if removed > 0 { parts.append("\(removed) removed") }
        callFeedback = CallFeedback(
            message: "Updated from photo — \(numbers.count) called" + (parts.isEmpty ? ", no changes" : " (\(parts.joined(separator: ", ")))"),
            isWarning: false
        )
    }

    func undoLastCall() {
        if let undone = game.undoLastCall() {
            callFeedback = CallFeedback(message: "Removed \(BingoColumn.label(for: undone))", isWarning: false)
        }
    }

    // MARK: Adding boards from photos

    /// Boards whose photo is still being read (shown as "Reading…" in the board list).
    private(set) var scanningBoardIDs: Set<UUID> = []

    /// Squares the scanner wasn't sure about, per board, so the editor can highlight them
    /// even for boards scanned in bulk. Cleared as the person checks each square.
    var uncertainCells: [UUID: Set<Cell>] = [:]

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
        let boardIDs = game.addGroupedBoards(columns.map { $0.map(\.reading.numbers) })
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
              let reading = try? await BoardRecognizer.recognize(cgImage, orientation: image.visionOrientation),
              let index = game.boards.firstIndex(where: { $0.id == boardID })  // may have been deleted meanwhile
        else { return }
        game.boards[index].replaceNumbers(with: reading.numbers)
        uncertainCells[boardID] = reading.uncertainCells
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
    let message: String
    let isWarning: Bool
}

extension GameStore {
    /// A store pre-filled with sample boards, for SwiftUI previews.
    static var preview: GameStore {
        let store = GameStore(fileURL: URL.temporaryDirectory.appending(path: "preview-game.json"),
                              patternsURL: URL.temporaryDirectory.appending(path: "preview-patterns.json"),
                              pastGamesURL: URL.temporaryDirectory.appending(path: "preview-past-games.json"))
        var boards: [BingoBoard] = []
        for index in 0..<5 {
            var board = BingoBoard(name: "Board \(index + 1)")
            for cell in Cell.all where !cell.isCenter {
                board[cell] = cell.column * 15 + ((cell.row * 3 + index * 2) % 15) + 1
            }
            boards.append(board)
        }
        store.game = BingoGame(boards: boards, activeBoardIDs: boards.prefix(3).map(\.id),
                               calls: [1, 16, 47, 61, 9, 22])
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
