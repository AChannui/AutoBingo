import BingoKit
import BingoRecognition
import SwiftUI

/// Fixes one card of a sheet before any boards are added: type over wrong or missing numbers, or
/// adjust the crop and read just this card again. Nothing changes until "Done" is tapped.
struct SheetCardFixView: View {
    let title: String
    let onDone: (ScannedCard) -> Void
    private let startAt: Cell?

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedCell: Cell?
    @State private var board: BingoBoard
    @State private var uncertainCells: Set<Cell>
    @State private var photo: CroppedPhoto

    @State private var isScanning = false
    @State private var scanMessage: String?
    @State private var recropping: CroppedPhoto?
    @State private var showingFullPhoto = false
    /// The card as it was before the last rescan, for "Undo rescan".
    @State private var beforeRescan: ScannedCard?

    /// `startAt` opens the keyboard on that square.
    init(title: String, scan: ScannedCard, startAt: Cell?, onDone: @escaping (ScannedCard) -> Void) {
        self.title = title
        self.startAt = startAt
        self.onDone = onDone
        _board = State(initialValue: BingoBoard(name: title, numbers: scan.reading.numbers,
                                                 cardNumber: scan.reading.cardNumber))
        _uncertainCells = State(initialValue: scan.reading.uncertainCells)
        _photo = State(initialValue: scan.photo)
    }

    private var current: ScannedCard {
        ScannedCard(reading: BoardReading(numbers: board.numbers, uncertainCells: uncertainCells,
                                          cardNumber: board.cardNumber), photo: photo)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Button { showingFullPhoto = true } label: {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .frame(maxWidth: .infinity, maxHeight: 230)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View photo")

                    rescanSection

                    CardNumberField(board: $board)
                        .disabled(isScanning)

                    BoardNumbersEditor(board: $board, uncertainCells: $uncertainCells, focus: $focusedCell)
                        .disabled(isScanning)
                        .opacity(isScanning ? 0.4 : 1)

                    if !uncertainCells.isEmpty {
                        Button("Yellow squares are right", systemImage: "checkmark") { uncertainCells = [] }
                            .font(.subheadline)
                    }
                    BoardIssueList(board: board, hasUncertainCells: !uncertainCells.isEmpty)
                }
                .padding()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onDone(current)
                        dismiss()
                    }
                    .disabled(isScanning)
                }
            }
        }
        .interactiveDismissDisabled()
        .task { focusedCell = startAt }
        .fullScreenCover(isPresented: $showingFullPhoto) { FullPhotoView(image: photo.image) }
        .fullScreenCover(item: $recropping) { old in
            PhotoCropView(image: old.original, initialCrop: old.crop) { result in
                recropping = nil
                if let result { rescan(result) }
            }
        }
    }

    @ViewBuilder
    private var rescanSection: some View {
        if isScanning {
            ProgressView("Reading the card…")
                .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button("Adjust crop & rescan", systemImage: "crop") {
                        focusedCell = nil
                        recropping = photo
                    }
                    if let previous = beforeRescan {
                        Spacer()
                        Button("Undo rescan", systemImage: "arrow.uturn.backward") {
                            show(previous)
                            beforeRescan = nil
                            scanMessage = nil
                        }
                    }
                }
                if let scanMessage {
                    Text(scanMessage).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
        }
    }

    private func show(_ scan: ScannedCard) {
        board.replaceNumbers(with: scan.reading.numbers)
        board.setCardNumber(scan.reading.cardNumber)
        uncertainCells = scan.reading.uncertainCells
        photo = scan.photo
    }

    private func rescan(_ newPhoto: CroppedPhoto) {
        let before = current
        photo = newPhoto   // kept even if reading fails, so the crop can be nudged again
        isScanning = true
        scanMessage = nil
        Task {
            defer { isScanning = false }
            let image = newPhoto.image
            guard let cgImage = image.cgImageForVision,
                  let rescanned = try? await SheetRecognizer.recognizeOneCard(cgImage, orientation: image.visionOrientation,
                                                                                 readsCardNumber: CardNumberSetting.isOn),
                  rescanned.quality >= SheetCard.minimumNumbers
            else {
                scanMessage = "Couldn't read the card in this crop, so the numbers weren't changed."
                return
            }
            let reading = rescanned.fillingGaps(from: before.reading)
            show(ScannedCard(reading: reading, photo: newPhoto))
            beforeRescan = before
            let missing = Cell.all.filter { !$0.isCenter && reading.numbers[$0.index] == nil }.count
            scanMessage = missing == 0
                ? "Rescanned. Compare the numbers with the photo."
                : "\(missing) square\(missing == 1 ? "" : "s") still empty. Type \(missing == 1 ? "it" : "them") in below."
        }
    }
}
