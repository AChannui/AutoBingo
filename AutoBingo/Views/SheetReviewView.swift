import BingoKit
import BingoRecognition
import SwiftUI

/// Reads a photo of a sheet of six cards and shows what was found, as a left and a right group
/// of three, so each card can be compared with its photo, fixed, and ticked before any boards are added.
struct SheetReviewView: View {
    let photo: CroppedPhoto

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Nil while the photo is still being read.
    @State private var cards: [ReviewCard]?
    @State private var ticked: Set<SheetSlot> = []
    @State private var failure: String?
    @State private var cardToFix: CardToFix?

    /// One slot of the sheet. Its photo is the whole sheet if the card wasn't found, so the
    /// person can crop to it themselves.
    private struct ReviewCard: Identifiable {
        let slot: SheetSlot
        var scan: ScannedCard
        var isRead: Bool
        var id: SheetSlot { slot }
        var name: String { "\(slot.side == 0 ? "Left" : "Right") card \(slot.position + 1)" }
    }

    /// The card being fixed, and the square that was tapped to get there (if any).
    private struct CardToFix: Identifiable {
        let card: ReviewCard
        let square: Cell?
        var id: SheetSlot { card.slot }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let failure {
                    ContentUnavailableView("Couldn't read the sheet", systemImage: "camera.metering.unknown",
                                           description: Text(failure))
                } else if let cards {
                    review(cards)
                } else {
                    ProgressView("Reading 6 cards…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Check the cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(cards != nil)
        .task { await read() }
        .sheet(item: $cardToFix) { fix in
            SheetCardFixView(title: fix.card.name, scan: fix.card.scan, startAt: fix.square) { fixed in
                save(fixed, for: fix.card.slot)
            }
        }
    }

    // MARK: Reading

    private func read() async {
        guard cards == nil, failure == nil else { return }
        let image = photo.image
        guard let cgImage = image.cgImageForVision,
              let found = try? await SheetRecognizer.recognize(cgImage, orientation: image.visionOrientation,
                                                                   readsCardNumber: CardNumberSetting.isOn)
        else {
            failure = "Something went wrong reading this photo. Please try again."
            return
        }
        guard found.contains(where: \.isRead) else {
            failure = "Try a closer, straight-on photo in good light, with all 6 cards in view."
            return
        }
        let photos = await Self.cutOut(found, from: image)
        let result = found.map { card in
            ReviewCard(
                slot: card.slot,
                scan: ScannedCard(reading: card.isRead ? card.reading : .empty, photo: photos[card.slot] ?? photo),
                isRead: card.isRead
            )
        }
        ticked = Set(result.filter { $0.isRead && savedBoard(for: $0) == nil }.map(\.slot))
        cards = result
        if let slot = DemoLaunch.sheetCardToFix, let card = result.first(where: { $0.slot == slot }) {
            cardToFix = CardToFix(card: card, square: nil)
        }
    }

    /// The saved board with the same numbers, if this card was added before.
    private func savedBoard(for card: ReviewCard) -> BingoBoard? {
        store.game.board(withNumbers: card.scan.reading.numbers)
    }

    /// Puts a fixed card back, ticked unless it turns out to be one that's already saved.
    private func save(_ scan: ScannedCard, for slot: SheetSlot) {
        guard let index = cards?.firstIndex(where: { $0.slot == slot }) else { return }
        cards![index].scan = scan
        cards![index].isRead = scan.reading.filledCount > 0
        if cards![index].isRead && savedBoard(for: cards![index]) == nil {
            ticked.insert(slot)
        } else {
            ticked.remove(slot)
        }
    }

    /// Each card's own photo. Off the main thread, since cutting up a full-size photo takes a moment.
    private static func cutOut(_ cards: [SheetCard], from image: UIImage) async -> [SheetSlot: CroppedPhoto] {
        await Task.detached(priority: .userInitiated) {
            // Turn the photo upright once, instead of again for every card.
            let upright = image.cropped(toFraction: CroppedPhoto.fullFrame)
            var photos: [SheetSlot: CroppedPhoto] = [:]
            for card in cards {
                guard let area = card.area else { continue }
                let rect = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height)
                photos[card.slot] = CroppedPhoto(cardAt: rect, in: upright)
            }
            return photos
        }.value
    }

    // MARK: Checking

    private func review(_ cards: [ReviewCard]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Compare each card with its photo. Yellow squares need a closer look. Tap a square to fix it.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                // Side by side, like the sheet itself.
                HStack(alignment: .top, spacing: 14) {
                    column("Left group", cards.filter { $0.slot.side == 0 })
                    column("Right group", cards.filter { $0.slot.side == 1 })
                }
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                add(cards)
            } label: {
                Text(addTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(ticked.isEmpty)
            .padding()
            .background(.bar)
        }
    }

    private func column(_ title: String, _ cards: [ReviewCard]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            ForEach(cards) { cardView($0) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func cardView(_ card: ReviewCard) -> some View {
        let name = "Card \(card.slot.position + 1)"
        let scan = card.scan
        VStack(alignment: .leading, spacing: 8) {
            if card.isRead {
                let isTicked = ticked.contains(card.slot)
                Button {
                    if isTicked { ticked.remove(card.slot) } else { ticked.insert(card.slot) }
                } label: {
                    HStack {
                        Image(systemName: isTicked ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isTicked ? Color.accentColor : .secondary)
                        Text(name).font(.subheadline.weight(.semibold))
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isTicked ? .isSelected : [])

                FiveByFiveGrid(spacing: 2) { cell in
                    Button { cardToFix = CardToFix(card: card, square: cell) } label: { square(cell, scan.reading) }
                        .buttonStyle(.plain)
                }
                    .fixedSize(horizontal: false, vertical: true)   // full width, whatever the height left over
                    .opacity(isTicked ? 1 : 0.5)

                Button { cardToFix = CardToFix(card: card, square: nil) } label: {
                    Image(uiImage: scan.photo.image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fix \(card.name)")

                if let cardNumber = scan.reading.cardNumber {
                    Text("No. \(cardNumber)").font(.caption.monospacedDigit())
                } else if CardNumberSetting.isOn {
                    Text("Card number not read").font(.caption).foregroundStyle(.secondary)
                }
                notes(card, scan.reading)
                fixButton("Fix", card)
            } else {
                Text(name).font(.subheadline.weight(.semibold))
                Label("Not read. Crop to this card, or type it in.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.warning)
                fixButton("Crop or type", card)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    private func fixButton(_ title: String, _ card: ReviewCard) -> some View {
        Button { cardToFix = CardToFix(card: card, square: nil) } label: {
            Label(title, systemImage: "pencil").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
        .accessibilityLabel("\(title), \(card.name)")
    }

    @ViewBuilder
    private func notes(_ card: ReviewCard, _ reading: BoardReading) -> some View {
        let empty = Cell.all.filter { !$0.isCenter && reading.numbers[$0.index] == nil }.count
        if let saved = savedBoard(for: card) {
            Label("Already saved as \(saved.name)\(store.game.isArchived(saved.id) ? " (archived)" : "")", systemImage: "doc.on.doc")
                .font(.caption)
                .foregroundStyle(.warning)
        }
        if empty > 0 {
            Label("\(empty) empty square\(empty == 1 ? "" : "s")", systemImage: "eye")
                .font(.caption)
                .foregroundStyle(.warning)
        }
    }

    private func square(_ cell: Cell, _ reading: BoardReading) -> some View {
        let number = reading.numbers[cell.index]
        let needsCheck = reading.uncertainCells.contains(cell) || (number == nil && !cell.isCenter)
        return Text(number.map(String.init) ?? (cell.isCenter ? "FREE" : "?"))
            .font(cell.isCenter && number == nil ? .system(size: 8, weight: .bold) : .footnote.weight(.semibold).monospacedDigit())
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(needsCheck ? Color.yellow.opacity(0.45) : Color(.tertiarySystemFill))
            )
            .accessibilityHint(needsCheck ? "Please check" : "")
    }

    // MARK: Adding

    private var addTitle: String {
        guard !ticked.isEmpty else { return "Tick the cards to add" }
        let groups = Set(ticked.map(\.side)).count
        return "Add \(ticked.count) board\(ticked.count == 1 ? "" : "s") in \(groups) group\(groups == 1 ? "" : "s")"
    }

    private func add(_ cards: [ReviewCard]) {
        store.addSheet((0..<SheetSlot.sides).map { side in
            cards.filter { $0.slot.side == side && ticked.contains($0.slot) }.map(\.scan)
        })
        dismiss()
    }
}
