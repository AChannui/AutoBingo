import BingoKit
import BingoRecognition
import SwiftUI

/// Screens reachable from the Boards list.
enum BoardsRoute: Hashable {
    case board(UUID)
    case group(UUID)
    case archive
}

/// Every saved board, split into the ones in play and the ones put aside, plus groups of boards.
/// Scan a whole stack of cards at once, then switch boards (or whole groups) in and out of play.
struct BoardSetupView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var path: [BoardsRoute] = []
    @State private var boardToDelete: BingoBoard?
    @State private var groupToDelete: BoardGroup?
    /// A photo of a sheet of cards, being read and checked before its boards are added.
    @State private var sheetPhoto: CroppedPhoto?

    // Select mode, for deleting many boards and groups at once.
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<BoardsRoute> = []
    @State private var confirmingBulkDelete = false

    private var game: BingoGame { store.game }
    private var isSelecting: Bool { editMode.isEditing }

    private var selectedBoardIDs: Set<UUID> {
        Set(selection.compactMap { if case .board(let id) = $0 { id } else { nil } })
    }
    private var selectedGroupIDs: Set<UUID> {
        Set(selection.compactMap { if case .group(let id) = $0 { id } else { nil } })
    }

    var body: some View {
        @Bindable var store = store

        NavigationStack(path: $path) {
            // Only make rows selectable in Select mode: with a selection binding, a tap
            // selects the row instead of following its NavigationLink.
            List(selection: isSelecting ? $selection : nil) {
                if !isSelecting {
                    Section {
                        BulkScanButtons { photos in store.addBoards(from: photos) }
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    } footer: {
                        Text("Scan cards one after another, or pick several photos at once. New boards are saved here — tap the circle (or swipe right) to play one.")
                    }

                    Section {
                        PhotoCaptureButtons(
                            cameraTitle: "Scan sheet of 6",
                            libraryTitle: "Choose a sheet photo",
                            onPhoto: { sheetPhoto = $0 }
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    } footer: {
                        Text("One photo of 6 cards, 3 on the left and 3 on the right. Each column of 3 becomes a group.")
                    }
                }

                groupsSection

                Section {
                    if game.activeBoards.isEmpty && !isSelecting {
                        Text("No boards in play. Tap the circle next to a saved board to play it.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(game.activeBoards) { row(for: $0) }
                } header: {
                    HStack {
                        Text("Playing (\(game.activeBoards.count))")
                        Spacer()
                        if !game.activeBoards.isEmpty && !isSelecting {
                            Button("Put all aside") { store.game.setActiveBoards([]) }
                                .font(.footnote)
                                .textCase(nil)
                        }
                    }
                }

                if !game.inactiveBoards.isEmpty {
                    Section {
                        ForEach(game.inactiveBoards) { row(for: $0) }
                    } header: {
                        HStack {
                            Text("Saved (\(game.inactiveBoards.count))")
                            Spacer()
                            if !isSelecting {
                                Button("Play all") {
                                    store.game.setActiveBoards(game.activeBoardIDs + game.inactiveBoards.map(\.id))
                                }
                                .font(.footnote)
                                .textCase(nil)
                            }
                        }
                    }
                }
            }
            .navigationTitle(isSelecting ? (selection.isEmpty ? "Select" : "\(selection.count) selected") : "Boards")
            .environment(\.editMode, $editMode)
            .onChange(of: editMode) { _, mode in if !mode.isEditing { selection = [] } }
            .sheet(item: $sheetPhoto) { SheetReviewView(photo: $0) }
            .navigationDestination(for: BoardsRoute.self) { route in
                switch route {
                case .board(let id):
                    if let index = store.game.boards.firstIndex(where: { $0.id == id }) {
                        BoardEditorView(board: $store.game.boards[index])
                    }
                case .group(let id):
                    if let index = store.game.groups.firstIndex(where: { $0.id == id }) {
                        GroupEditorView(group: $store.game.groups[index])
                    }
                case .archive:
                    ArchivedCardsView()
                }
            }
            .toolbar {
                if isSelecting {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { withAnimation { editMode = .inactive } }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        let allRoutes = Set(game.boards.map { BoardsRoute.board($0.id) } + game.groups.map { BoardsRoute.group($0.id) })
                        Button(selection == allRoutes ? "Select none" : "Select all") {
                            selection = selection == allRoutes ? [] : allRoutes
                        }
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete", systemImage: "trash", role: .destructive) { confirmingBulkDelete = true }
                            .tint(.red)
                            .disabled(selection.isEmpty)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Type in a board", systemImage: "plus") {
                            let board = BingoBoard(name: store.game.nextBoardName())
                            store.game.addBoard(board)
                            path = [.board(board.id)]
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Select") { withAnimation { editMode = .active } }
                            .disabled(game.boards.isEmpty && game.groups.isEmpty)
                    }
                }
            }
            .confirmationDialog(
                bulkDeleteTitle,
                isPresented: $confirmingBulkDelete,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    store.game.removeGroups(ids: selectedGroupIDs)
                    store.removeBoards(ids: selectedBoardIDs)
                    withAnimation { editMode = .inactive }
                }
            } message: {
                Text(selectedBoardIDs.isEmpty
                     ? "The boards in these groups stay saved."
                     : "Deleted boards' numbers and photos are removed from the phone. This can't be undone.")
            }
            .confirmationDialog(
                "Delete \(groupToDelete?.name ?? "group")?",
                isPresented: Binding(get: { groupToDelete != nil }, set: { if !$0 { groupToDelete = nil } }),
                titleVisibility: .visible,
                presenting: groupToDelete
            ) { group in
                Button("Delete group", role: .destructive) { store.game.removeGroup(id: group.id) }
            } message: { _ in
                Text("Its boards stay saved.")
            }
            .confirmationDialog(
                "Delete \(boardToDelete?.name ?? "board")?",
                isPresented: Binding(get: { boardToDelete != nil }, set: { if !$0 { boardToDelete = nil } }),
                titleVisibility: .visible,
                presenting: boardToDelete
            ) { board in
                Button("Delete board", role: .destructive) { store.removeBoard(id: board.id) }
            } message: { _ in
                Text("Its numbers and photo will be removed from the phone.")
            }
            .task {
                BoardPhotoStore.removePhotos(except: store.game.boards.map(\.id))
                let demoPhotos = DemoLaunch.takeBulkBoardImages()
                if !demoPhotos.isEmpty { store.addBoards(from: demoPhotos.map { CroppedPhoto(original: $0) }) }
                if let image = DemoLaunch.takeSheetImage() { sheetPhoto = CroppedPhoto(original: image) }
                if DemoLaunch.shouldOpenDemoBoard() {
                    if store.game.boards.isEmpty { store.game.addBoard(BingoBoard(name: "Board 1"), active: true) }
                    if let first = store.game.boards.first { path = [.board(first.id)] }
                }
            }
        }
    }

    private var bulkDeleteTitle: String {
        let boards = selectedBoardIDs.count, groups = selectedGroupIDs.count
        let parts = [
            boards > 0 ? "\(boards) board\(boards == 1 ? "" : "s")" : nil,
            groups > 0 ? "\(groups) group\(groups == 1 ? "" : "s")" : nil,
        ].compactMap { $0 }
        return "Delete \(parts.joined(separator: " and "))?"
    }

    private func row(for board: BingoBoard) -> some View {
        let isActive = game.isActive(board.id)
        return HStack(spacing: 12) {
            if !isSelecting {
                Button {
                    withAnimation { store.game.setActive(!isActive, boardID: board.id) }
                } label: {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isActive ? Color.accentColor : .secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isActive ? "Stop playing \(board.name)" : "Play \(board.name)")
            }

            NavigationLink(value: BoardsRoute.board(board.id)) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(board.name)
                        let groupNames = game.groups(containing: board.id).map(\.name)
                        if !groupNames.isEmpty {
                            Text(groupNames.joined(separator: ", "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    BoardStatusLabel(board: board)
                }
            }
        }
        .selectionTag(BoardsRoute.board(board.id), when: isSelecting)
        .swipeActions(edge: .leading) {
            if isActive {
                Button("Put aside", systemImage: "pause.fill") {
                    withAnimation { store.game.setActive(false, boardID: board.id) }
                }
                .tint(.gray)
            } else {
                Button("Play", systemImage: "play.fill") {
                    withAnimation { store.game.setActive(true, boardID: board.id) }
                }
                .tint(.success)
            }
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { boardToDelete = board }
        }
    }

    @ViewBuilder
    private var groupsSection: some View {
        Section {
            ForEach(game.groups) { group in
                NavigationLink(value: BoardsRoute.group(group.id)) {
                    GroupRow(group: group, showsPlayButton: !isSelecting)
                }
                .selectionTag(BoardsRoute.group(group.id), when: isSelecting)
                .swipeActions(edge: .leading) {
                    if game.playState(of: group) == .playing {
                        Button("Stop", systemImage: "stop.fill") {
                            withAnimation { store.game.stopPlayingGroup(id: group.id) }
                        }
                        .tint(.gray)
                    } else if !game.boards(in: group).isEmpty {
                        Button("Play", systemImage: "play.fill") {
                            withAnimation { store.game.playGroup(id: group.id) }
                        }
                        .tint(.success)
                    }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { groupToDelete = group }
                }
            }
            if !isSelecting {
                Button("New group", systemImage: "folder.badge.plus") {
                    // Start from whatever is playing — the common case is "save these as a set".
                    let id = store.game.addGroup(name: store.game.nextGroupName(), boardIDs: game.activeBoardIDs)
                    path = [.group(id)]
                }
            }
        } header: {
            Text("Groups")
        } footer: {
            if game.groups.isEmpty && !isSelecting {
                Text("Group boards to put a whole set into play at once. A new group starts with the boards playing now.")
            }
        }
    }
}

private extension View {
    /// Tags a row for List selection only in Select mode. A tag whose type matches a
    /// NavigationLink's value makes the List treat taps as selection, so the link never opens.
    @ViewBuilder
    func selectionTag(_ route: BoardsRoute, when selecting: Bool) -> some View {
        if selecting { tag(route) } else { self }
    }
}

/// A group in the Boards list: its name, size, and a button to play just this group.
private struct GroupRow: View {
    let group: BoardGroup
    var showsPlayButton = true
    @Environment(GameStore.self) private var store

    var body: some View {
        let state = store.game.playState(of: group)
        let count = store.game.boards(in: group).count
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                Text("\(count) board\(count == 1 ? "" : "s")\(stateText(state))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if state == .playing {
                Label("Playing", systemImage: "play.fill")
                    .font(.subheadline)
                    .foregroundStyle(.success)
            } else if showsPlayButton {
                Button("Play") { withAnimation { store.game.playGroup(id: group.id) } }
                    .buttonStyle(.bordered)
                    .disabled(count == 0)
            }
        }
    }

    private func stateText(_ state: BingoGame.GroupPlayState) -> String {
        switch state {
        case .notPlaying, .playing: ""
        case .partlyPlaying: " · some playing"
        case .playingWithOthers: " · all playing, with others"
        }
    }
}

/// "Ready", "Empty", "Reading…" or how many problems a board has.
struct BoardStatusLabel: View {
    let board: BingoBoard
    @Environment(GameStore.self) private var store

    var body: some View {
        if store.scanningBoardIDs.contains(board.id) {
            HStack(spacing: 6) {
                ProgressView()
                Text("Reading…")
            }
            .foregroundStyle(.secondary)
        } else if board.isEmpty {
            Text("Empty").foregroundStyle(.secondary)
        } else if store.reviewCount(for: board) == 0 {
            Label("Ready", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.success)
        } else {
            let count = store.reviewCount(for: board)
            Label("\(count) to check", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.warning)
        }
    }
}

/// Scan or type one card's 25 numbers, with problems and doubtful scans highlighted.
struct BoardEditorView: View {
    @Binding var board: BingoBoard
    @Environment(GameStore.self) private var store
    @FocusState private var focusedCell: Cell?
    @State private var confirmingClear = false
    @State private var confirmingArchive = false

    // Scanning
    @State private var isScanning = false
    /// The last photo scanned into this board (saved, so it comes back when the board is reopened).
    @State private var scannedPhoto: CroppedPhoto?
    @State private var showingFullPhoto = false
    @State private var recropping: CroppedPhoto?
    @State private var scanMessage: String?
    /// Kept in the store so squares flagged by a bulk scan are still highlighted here.
    private var uncertainCells: Set<Cell> {
        get { store.uncertainCells[board.id] ?? [] }
        nonmutating set { store.uncertainCells[board.id] = newValue.isEmpty ? nil : newValue }
    }
    @State private var boardBeforeScan: BingoBoard?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TextField("Board name", text: $board.name)
                    .font(.title2.weight(.semibold))
                    .textFieldStyle(.roundedBorder)

                CardNumberField(board: $board)

                if store.game.isArchived(board.id) {
                    HStack {
                        Label("Archived", systemImage: "archivebox").foregroundStyle(.secondary)
                        Spacer()
                        Button("Restore card", systemImage: "arrow.uturn.backward") {
                            withAnimation { store.game.setArchived(false, boardIDs: [board.id]) }
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    Toggle("Playing this board", isOn: Binding(
                        get: { store.game.isActive(board.id) },
                        set: { store.game.setActive($0, boardID: board.id) }
                    ))
                }

                scanSection

                BoardNumbersEditor(
                    board: $board,
                    uncertainCells: Binding(get: { uncertainCells }, set: { uncertainCells = $0 }),
                    focus: $focusedCell
                )
                .disabled(isScanning)
                .opacity(isScanning ? 0.4 : 1)

                if board.isEmpty {
                    Text("Scan the card above, or tap a square to type. Leave the center blank if it's a FREE space.")
                        .foregroundStyle(.secondary)
                } else {
                    if !uncertainCells.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("The camera wasn't sure about the yellow squares. Check them against your card.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("These are right", systemImage: "checkmark") { uncertainCells = [] }
                                .buttonStyle(.bordered)
                                .disabled(isScanning)
                        }
                    }
                    BoardIssueList(board: board, hasUncertainCells: !uncertainCells.isEmpty)
                }

                if !store.game.isArchived(board.id) {
                    ArchiveButton(title: "Archive card", name: board.name, boardIDs: [board.id],
                                  isConfirming: $confirmingArchive)
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                }
            }
            .padding()
        }
        .navigationTitle(board.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Clear", role: .destructive) { confirmingClear = true }
                    .disabled(board.isEmpty)
            }
        }
        .confirmationDialog("Clear all numbers on \(board.name)?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear board", role: .destructive) {
                board.clear()
                uncertainCells = []
            }
        }
        .fullScreenCover(isPresented: $showingFullPhoto) {
            if let scannedPhoto { FullPhotoView(image: scannedPhoto.image) }
        }
        .fullScreenCover(item: $recropping) { photo in
            PhotoCropView(image: photo.original, initialCrop: photo.crop) { result in
                recropping = nil
                if let result { scan(result) }
            }
        }
        .task {
            if let image = DemoLaunch.takeBoardImage() {
                scan(CroppedPhoto(original: image))
            } else if scannedPhoto == nil {
                scannedPhoto = await BoardPhotoStore.load(for: board.id)
            }
        }
    }

    // MARK: Scanning

    @ViewBuilder
    private var scanSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isScanning {
                ProgressView("Reading the card…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                PhotoCaptureButtons(
                    cameraTitle: board.isEmpty ? "Scan card" : "Rescan card",
                    libraryTitle: "Choose a photo of the card",
                    onPhoto: scan
                )
            }

            if let scannedPhoto, !isScanning {
                HStack(alignment: .top, spacing: 12) {
                    Button { showingFullPhoto = true } label: {
                        Image(uiImage: scannedPhoto.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .accessibilityLabel("View scanned photo")

                    VStack(alignment: .leading, spacing: 6) {
                        if let scanMessage {
                            Text(scanMessage)
                                .font(.subheadline)
                        } else {
                            Text("Last scanned photo")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if !uncertainCells.isEmpty {
                            Label("Check the yellow squares", systemImage: "eye")
                                .font(.subheadline)
                                .foregroundStyle(.warning)
                        }
                        Button("Adjust crop & rescan", systemImage: "crop") {
                            recropping = scannedPhoto
                        }
                        .font(.subheadline)
                        if let previous = boardBeforeScan {
                            Button("Undo scan", systemImage: "arrow.uturn.backward") {
                                board.replaceNumbers(with: previous.numbers)
                                board.setCardNumber(previous.cardNumber)
                                boardBeforeScan = nil
                                uncertainCells = []
                                scanMessage = nil
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
        }
    }

    private func scan(_ photo: CroppedPhoto) {
        let image = photo.image
        // Keep the photo even if reading fails — that's exactly when a re-crop helps.
        scannedPhoto = photo
        BoardPhotoStore.save(photo, for: board.id)
        guard let cgImage = image.cgImageForVision else {
            scanMessage = "Couldn't read this image."
            return
        }
        focusedCell = nil
        isScanning = true
        scanMessage = nil

        Task {
            defer { isScanning = false }
            do {
                let reading = try await BoardRecognizer.recognize(cgImage, orientation: image.visionOrientation,
                                                                  readsCardNumber: CardNumberSetting.isOn)
                guard reading.filledCount > 0 else {
                    scanMessage = "Couldn't find the card's numbers. Try adjusting the crop, or a closer, straight-on photo in good light."
                    return
                }
                boardBeforeScan = board
                // If the number wasn't read, keep the one from before, unless the photo turns out to
                // be of another card. An empty card may have had its number typed in first.
                let keepsNumber = board.isEmpty || reading.isSameCard(as: board.numbers)
                board.setCardNumber(reading.cardNumber ?? (keepsNumber ? board.cardNumber : nil))
                board.replaceNumbers(with: reading.numbers)
                uncertainCells = reading.uncertainCells
                let expected = reading.numbers[Cell.center.index] == nil ? 24 : 25
                scanMessage = reading.filledCount >= expected
                    ? "Read all \(reading.filledCount) numbers. Compare them with your card (tap the photo to zoom)."
                    : "Read \(reading.filledCount) of \(expected) numbers — fill in the empty squares."
            } catch {
                scanMessage = "Scanning failed: \(error.localizedDescription)"
            }
        }
    }
}

extension CroppedPhoto: Identifiable {
    var id: ObjectIdentifier { ObjectIdentifier(original) }
}

/// The scanned photo, full screen, pinch to zoom — for comparing against the typed grid.
struct FullPhotoView: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        NavigationStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale * pinch)
                .gesture(
                    MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { value in scale = min(5, max(1, scale * value.magnification)) }
                )
                .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2.5 } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}

#Preview("Light") {
    BoardSetupView()
        .environment(GameStore.preview)
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    BoardSetupView()
        .environment(GameStore.preview)
        .preferredColorScheme(.dark)
}
