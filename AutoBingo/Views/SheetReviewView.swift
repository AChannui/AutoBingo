import BingoKit
import BingoRecognition
import SwiftUI

/// Reads a photo of a sheet of six cards and shows what was found, as a left and a right group
/// of three, so each card can be compared with its photo and ticked before any boards are added.
struct SheetReviewView: View {
    let photo: CroppedPhoto

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Nil while the photo is still being read.
    @State private var cards: [ReviewCard]?
    @State private var ticked: Set<SheetSlot> = []
    @State private var failure: String?
    @State private var cardToZoom: ReviewCard?

    /// One slot of the sheet. `scan` is nil if the card couldn't be read.
    private struct ReviewCard: Identifiable {
        let slot: SheetSlot
        let scan: ScannedCard?
        /// The saved board with the same numbers, if this card was added before.
        let alreadySavedAs: String?
        var id: SheetSlot { slot }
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
        .interactiveDismissDisabled(!ticked.isEmpty)
        .task { await read() }
        .fullScreenCover(item: $cardToZoom) { card in
            if let scan = card.scan { FullPhotoView(image: scan.photo.image) }
        }
    }

    // MARK: Reading

    private func read() async {
        guard cards == nil, failure == nil else { return }
        let image = photo.image
        guard let cgImage = image.cgImageForVision,
              let found = try? await SheetRecognizer.recognize(cgImage, orientation: image.visionOrientation)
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
            let scan = card.isRead ? photos[card.slot].map { ScannedCard(reading: card.reading, photo: $0) } : nil
            return ReviewCard(
                slot: card.slot,
                scan: scan,
                alreadySavedAs: scan.flatMap { store.game.board(withNumbers: $0.reading.numbers)?.name }
            )
        }
        ticked = Set(result.filter { $0.scan != nil && $0.alreadySavedAs == nil }.map(\.slot))
        cards = result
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
                Text("Compare each card with its photo. Yellow squares need a closer look; you can fix numbers after adding.")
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
        VStack(alignment: .leading, spacing: 8) {
            if let scan = card.scan {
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

                FiveByFiveGrid(spacing: 2) { cell in square(cell, scan.reading) }
                    .fixedSize(horizontal: false, vertical: true)   // full width, whatever the height left over
                    .opacity(isTicked ? 1 : 0.5)

                Button { cardToZoom = card } label: {
                    Image(uiImage: scan.photo.image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View photo of \(name)")

                notes(card, scan.reading)
            } else {
                Text(name).font(.subheadline.weight(.semibold))
                Label("Not read. Scan this card on its own.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    @ViewBuilder
    private func notes(_ card: ReviewCard, _ reading: BoardReading) -> some View {
        let empty = Cell.all.filter { !$0.isCenter && reading.numbers[$0.index] == nil }.count
        if let saved = card.alreadySavedAs {
            Label("Already saved as \(saved)", systemImage: "doc.on.doc")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        if empty > 0 {
            Label("\(empty) empty square\(empty == 1 ? "" : "s")", systemImage: "eye")
                .font(.caption)
                .foregroundStyle(.orange)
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
            cards.filter { $0.slot.side == side && ticked.contains($0.slot) }.compactMap(\.scan)
        })
        dismiss()
    }
}
