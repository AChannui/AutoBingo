import BingoKit
import SwiftUI

/// The game screen: every board in play at a glance (closest to winning first), the chosen board
/// big, the 75 numbers with the called ones lit, and a call bar always within thumb reach.
/// The screen stays awake only while this screen is open.
struct PlayView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedBoardID: UUID?
    @State private var showingKeypad = false
    @State private var showingRule = false
    @State private var confirmingEnd = false
    @State private var wantsCamera = false
    @State private var wantsLibrary = false
    /// Set while the keypad closes, so the camera or photo picker opens only once it's gone.
    @State private var afterKeypad: KeypadPhotoRequest?
    @State private var photoToConfirm: PendingPhoto?
    /// Winning boards whose BINGO screen was already closed, so it doesn't pop up again.
    @State private var acknowledgedWinners: Set<UUID> = []
    @State private var haptics = GameHaptics()

    private var game: BingoGame { store.game }

    /// Boards in play, closest to winning first (ties keep their order).
    private var sortedBoards: [BingoBoard] {
        game.activeBoards.enumerated().sorted { a, b in
            let pa = game.progress(for: a.element), pb = game.progress(for: b.element)
            if pa.isWinner != pb.isWinner { return pa.isWinner }
            if pa.cellsAway != pb.cellsAway { return pa.cellsAway < pb.cellsAway }
            return a.offset < b.offset
        }
        .map(\.element)
    }

    private var selectedBoard: BingoBoard? {
        let boards = sortedBoards
        return boards.first { $0.id == selectedBoardID } ?? boards.first
    }

    private var winnerIDs: Set<UUID> { Set(game.winningBoards.map(\.id)) }
    private var showingBingo: Bool { !winnerIDs.isEmpty && !winnerIDs.isSubset(of: acknowledgedWinners) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ruleChip
                    if game.activeBoards.isEmpty {
                        ContentUnavailableView("No cards in play", systemImage: "square.grid.3x3",
                                               description: Text("End this game and start a new one to pick cards."))
                    } else {
                        miniBoards
                        if let board = selectedBoard {
                            BoardCardView(board: board,
                                          marked: game.markedCells(on: board),
                                          progress: game.progress(for: board),
                                          lastCall: game.lastCall,
                                          visibleCells: game.rule.usableCells,
                                          onCall: { store.applyCall($0) })
                        }
                    }
                    CalledNumbersBoard(called: game.calledNumbers, last: game.lastCall,
                                       callable: game.callableColumns) { store.applyCall($0) }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .animation(.default, value: game.calls)
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) { callBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // An HStack, not a Label: toolbars show only a Label's icon.
                    Button { dismiss() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "pause.fill").accessibilityHidden(true)
                            Text("Pause")
                        }
                    }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 4) {
                        Image(systemName: "sun.max").accessibilityHidden(true)
                        Text("Screen stays awake").lineLimit(1).fixedSize()
                    }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(.tertiarySystemFill)))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("End", role: .destructive) { confirmingEnd = true }
                        .tint(.red)
                        // Anchored to the button, so on iPhone the question pops up right by it.
                        .confirmationDialog("End this game?", isPresented: $confirmingEnd, titleVisibility: .visible) {
                            Button("End game", role: .destructive) {
                                store.endGame()
                                dismiss()
                            }
                            Button("Keep playing", role: .cancel) {}
                        } message: {
                            if PastGame(finishing: game) != nil {
                                Text("It's saved to Past games with its \(game.calls.count) called numbers.")
                            } else {
                                Text("Nothing has been called yet, so there's nothing to save.")
                            }
                        }
                }
            }
            .sheet(isPresented: $showingKeypad, onDismiss: {
                switch afterKeypad {
                case .camera: wantsCamera = true
                case .library: wantsLibrary = true
                case nil: break
                }
                afterKeypad = nil
            }) {
                CallKeypad { afterKeypad = $0 }
                    .presentationDetents([.fraction(0.62), .large])
                    // Solid, so marked squares behind the sheet don't tint the keys.
                    .presentationBackground(Color(.systemBackground))
            }
            .sheet(isPresented: $showingRule) { RuleSetupView() }
            .sheet(item: $photoToConfirm) { CallConfirmationView(photo: $0.photo) }
            .photoCaptureFlow(camera: $wantsCamera, library: $wantsLibrary) { photo in
                store.lastCallPhoto = photo
                photoToConfirm = PendingPhoto(photo: photo)
            }
            .overlay {
                if showingBingo {
                    BingoTakeover(winners: game.winningBoards) {
                        acknowledgedWinners.formUnion(winnerIDs)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.default, value: showingBingo)
            // A strong buzz instead of a sound: bingo rooms are quiet and the player must claim it.
            .onChange(of: showingBingo) { _, isShowing in
                guard isShowing else { return }
                // A keypad kept open would cover the BINGO screen.
                showingKeypad = false
                haptics.play(.bingo)
            }
            .onChange(of: game.calls) { old, new in buzz(from: old, to: new) }
            // A win taken back with Undo (a mistyped number) can be announced again later.
            .onChange(of: winnerIDs) { _, winners in acknowledgedWinners.formIntersection(winners) }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                if DemoLaunch.screen == "keypad" { showingKeypad = true }
                if let image = DemoLaunch.callImage {
                    let photo = CroppedPhoto(original: image)
                    store.lastCallPhoto = photo
                    photoToConfirm = PendingPhoto(photo: photo)
                }
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }

    /// Buzzes for calls that were just added, however they came in. A bingo has its own buzz, and
    /// taking calls back is silent.
    private func buzz(from old: [Int], to new: [Int]) {
        let added = Set(new).subtracting(old)
        guard !added.isEmpty, !showingBingo else { return }
        if !game.boardsNewlyOneAway(since: old).isEmpty {
            haptics.play(.oneAway)
        } else if added.contains(where: { !game.boardsHit(by: $0).isEmpty }) {
            haptics.play(.hit)
        }
    }

    private var ruleChip: some View {
        Button { showingRule = true } label: {
            HStack(spacing: 6) {
                Text(game.rule.name)
                Text("·")
                Text(game.freeCenter ? "free center" : "no free center")
                Image(systemName: "chevron.right").font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityHint("Change the winning rule")
    }

    private var miniBoards: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(sortedBoards) { board in
                MiniBoardButton(board: board, isSelected: board.id == selectedBoard?.id) {
                    selectedBoardID = board.id
                }
            }
        }
    }

    private var callBar: some View {
        VStack(spacing: 8) {
            if let feedback = store.callFeedback {
                CallFeedbackBanner(feedback: feedback)
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Last call")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(game.lastCall.map(BingoColumn.label(for:)) ?? "–")
                        .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                }
                .accessibilityElement(children: .combine)
                Spacer()
                // Undo and Redo share one pill, in the usual order, and never move. Redo is greyed
                // out until something has been undone.
                HStack(spacing: 0) {
                    Button { store.undoLastCall() } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.title3.weight(.semibold))
                            .frame(width: 46, height: 48)
                            .contentShape(Rectangle())
                    }
                    .disabled(game.calls.isEmpty)
                    .opacity(game.calls.isEmpty ? 0.3 : 1)
                    .accessibilityLabel("Undo last call")

                    Divider().frame(height: 24)

                    Button { store.redoLastCall() } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .font(.title3.weight(.semibold))
                            .frame(width: 46, height: 48)
                            .contentShape(Rectangle())
                    }
                    .disabled(store.undoneCalls.isEmpty)
                    .opacity(store.undoneCalls.isEmpty ? 0.3 : 1)
                    .accessibilityLabel(store.undoneCalls.last.map { "Redo, put back \(BingoColumn.label(for: $0))" } ?? "Redo")
                }
                .buttonStyle(.plain)
                .background(Capsule().fill(Color(.tertiarySystemFill)))

                Button { showingKeypad = true } label: {
                    Image(systemName: "circle.grid.3x3.fill")
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Type a number")

                // Tap opens the camera; touch and hold offers a photo from the library instead.
                Menu {
                    Button("Take photo", systemImage: "camera") { wantsCamera = true }
                    Button("Choose from Photos", systemImage: "photo.on.rectangle") { wantsLibrary = true }
                } label: {
                    Image(systemName: "camera.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 68, height: 68)
                        .background(Circle().fill(Color.accentColor))
                        .shadow(color: Color.accentColor.opacity(0.35), radius: 8, y: 3)
                } primaryAction: {
                    wantsCamera = true
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("Photograph the screen")
                .accessibilityHint("Touch and hold to choose a photo instead")
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }
}

/// Says what the last call did, readable at a glance: green for a hit, grey for a miss.
private struct CallFeedbackBanner: View {
    let feedback: CallFeedback

    var body: some View {
        Label(feedback.message, systemImage: icon)
            .font(.subheadline.weight(feedback.kind == .info ? .regular : .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 12).fill(background))
            .animation(.snappy, value: feedback)
    }

    private var icon: String {
        switch feedback.kind {
        case .hit: "checkmark.circle.fill"
        case .miss: "xmark.circle"
        case .info: "info.circle"
        case .warning: "exclamationmark.triangle"
        }
    }

    private var foreground: Color {
        switch feedback.kind {
        case .hit: .white
        case .miss: .primary
        case .info: .secondary
        case .warning: .warning
        }
    }

    private var background: Color {
        switch feedback.kind {
        case .hit: .successFill
        case .miss, .warning: Color(.tertiarySystemFill)
        case .info: .clear
        }
    }
}

/// A small board for the at-a-glance row: name, how close it is, and its marks.
private struct MiniBoardButton: View {
    let board: BingoBoard
    let isSelected: Bool
    let action: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let progress = store.game.progress(for: board)
        let marked = store.game.markedCells(on: board)
        let usable = store.game.rule.usableCells
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(board.name).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(status(progress))
                        .fontWeight(progress.cellsAway <= 1 ? .bold : .regular)
                        .foregroundStyle(statusColor(progress))
                }
                .font(.caption2)
                FiveByFiveGrid(showsHeader: false, spacing: 2) { cell in
                    if usable.contains(cell) {
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(fill(cell, marked: marked, progress: progress))
                            .overlay {
                                if progress.highlightCells.contains(cell) && !marked.contains(cell) && !progress.isWinner {
                                    RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color.orange, lineWidth: 1.5)
                                }
                            }
                            .aspectRatio(1, contentMode: .fit)
                    } else {
                        BlankCellView()
                    }
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(board.name), \(status(progress))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func fill(_ cell: Cell, marked: Set<Cell>, progress: RuleProgress) -> Color {
        if progress.isWinner && progress.winningCells.contains(cell) { return .success }
        if marked.contains(cell) { return .accentColor }
        return Color(.tertiarySystemFill)
    }

    private func status(_ progress: RuleProgress) -> String {
        if board.isEmpty { return "empty" }
        if progress.isWinner { return "BINGO" }
        return "\(progress.cellsAway) to go"
    }

    private func statusColor(_ progress: RuleProgress) -> Color {
        if progress.isWinner { return .success }
        return progress.cellsAway <= 1 ? .orange : .secondary
    }
}

/// All 75 numbers, five rows of fifteen, with the called ones lit and the last one dark.
/// Rows for columns the rule never uses are left out.
struct CalledNumbersBoard: View {
    let called: Set<Int>
    let last: Int?
    let callable: Set<BingoColumn>
    /// When set, tapping a number that isn't called yet calls it.
    var onCall: ((Int) -> Void)?

    /// A column out of play still shows if it has called numbers (the rule changed, or they came
    /// from a photo of the caller's board), so none are hidden. The rest of it can't be tapped.
    private var columns: [BingoColumn] {
        BingoColumn.allCases.filter { callable.contains($0) || !called.isDisjoint(with: $0.range) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(onCall == nil ? "\(called.count) called" : "\(called.count) called · tap a number to call it")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                ForEach(columns) { column in
                    GridRow {
                        ForEach(1...15, id: \.self) { offset in
                            let number = column.rawValue * 15 + offset
                            if let onCall, !called.contains(number), callable.contains(column) {
                                Button { onCall(number) } label: { numberCell(number) }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Call \(BingoColumn.label(for: number))")
                            } else {
                                numberCell(number)
                                    .opacity(called.contains(number) ? 1 : 0.35)
                                    .accessibilityLabel(BingoColumn.label(for: number)
                                        + (called.contains(number) ? ", called" : ", not used this game"))
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
        .accessibilityElement(children: onCall == nil ? .ignore : .contain)
        .accessibilityLabel("\(called.count) numbers called")
    }

    private func numberCell(_ number: Int) -> some View {
        let isCalled = called.contains(number)
        let isLast = number == last
        return Text("\(number)")
            .font(.system(size: onCall == nil ? 9 : 12, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Fifteen across leaves little width, so tappable numbers are taller to be easier to hit.
            .frame(maxWidth: .infinity, minHeight: onCall == nil ? nil : 38)
            .aspectRatio(onCall == nil ? 1 : nil, contentMode: .fit)
            .background(RoundedRectangle(cornerRadius: 3)
                .fill(isLast ? Color.primary : (isCalled ? Color.accentColor : Color(.tertiarySystemFill))))
            .foregroundStyle(isLast ? Color(.systemBackground) : (isCalled ? Color.white : Color.secondary))
    }
}

/// What the keypad asked for as it closed: a photo of the caller's board, from the camera or library.
enum KeypadPhotoRequest {
    case camera
    case library
}

/// Type a call by hand, two ways: a B-I-N-G-O pad (pick a column, tap the number) or a phone-style
/// numpad (type the digits, then Call). The style picked last time is kept. Called numbers can't
/// be called again.
private struct CallKeypad: View {
    let onPhoto: (KeypadPhotoRequest) -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("keypadStyle") private var style: KeypadStyle = .columns
    /// For fast games: calling a number leaves the keypad up, ready for the next one.
    @AppStorage("keepKeypadOpen") private var keepOpen = false
    @State private var column: BingoColumn = .b
    @State private var typed = ""

    enum KeypadStyle: String, CaseIterable, Identifiable {
        case columns = "B-I-N-G-O"
        case numpad = "Numpad"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Picker("Keypad", selection: $style) {
                    ForEach(KeypadStyle.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch style {
                case .columns: columnPad
                case .numpad: numpad
                }

                HStack(spacing: 8) {
                    Button {
                        onPhoto(.camera)
                        dismiss()
                    } label: {
                        Label("Missed some? Scan the board", systemImage: "tablecells")
                            .font(.subheadline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        onPhoto(.library)
                        dismiss()
                    } label: {
                        Image(systemName: "photo.on.rectangle")
                            .accessibilityLabel("Choose a photo from Photos")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Type a call")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    keepOpenButton
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear {
                // Start on the last call's column, if the rule still uses it.
                if let last = store.game.lastCall, let current = BingoColumn(number: last) { column = current }
                if !columns.contains(column), let first = columns.first { column = first }
            }
        }
    }

    /// Not a button-style Toggle: in a toolbar its blue "on" shape sits inside the button's own
    /// outline and doesn't line up. A prominent button fills the whole shape.
    private var keepOpenButton: some View {
        Group {
            if keepOpen {
                Button("Keep open") { keepOpen = false }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Keep open") { keepOpen = true }
            }
        }
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(keepOpen ? "On" : "Off")
        .accessibilityHint("Leaves the keypad up after each call")
    }

    /// Hit or miss for the last call, and Undo, as the open keypad covers the call bar.
    private var lastResult: some View {
        HStack(spacing: 8) {
            CallFeedbackBanner(feedback: store.callFeedback
                ?? CallFeedback(message: "Ready for the next number", kind: .info))
            Button { store.undoLastCall() } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.game.calls.isEmpty)
            .opacity(store.game.calls.isEmpty ? 0.3 : 1)
            .accessibilityLabel("Undo last call")
        }
    }

    // MARK: B-I-N-G-O pad

    /// Only the letters this game's rule uses.
    private var columns: [BingoColumn] { store.game.callableColumns.sorted() }

    private var columnPad: some View {
        VStack(spacing: 14) {
            if keepOpen { lastResult }

            Picker("Column", selection: $column) {
                ForEach(columns) { Text($0.letter).tag($0) }
            }
            .pickerStyle(.segmented)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(1...15, id: \.self) { offset in
                    let number = column.rawValue * 15 + offset
                    let isCalled = store.game.calledNumbers.contains(number)
                    Button {
                        call(number)
                    } label: {
                        Text("\(number)")
                            .font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                            .strikethrough(isCalled)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(RoundedRectangle(cornerRadius: 12)
                                .fill(isCalled ? Color(.tertiarySystemFill) : Color.accentColor.opacity(0.14)))
                            .foregroundStyle(isCalled ? Color.secondary : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(isCalled)
                    .accessibilityLabel(BingoColumn.label(for: number) + (isCalled ? ", already called" : ""))
                }
            }
        }
    }

    // MARK: Numpad

    private var typedNumber: Int? { Int(typed) }

    /// Why the typed number can't be called, if it can't.
    private var problem: String? {
        guard let number = typedNumber else { return nil }
        if !(1...75).contains(number) { return "Bingo numbers go from 1 to 75" }
        if store.game.calledNumbers.contains(number) { return "\(BingoColumn.label(for: number)) is already called" }
        return store.notAllowedMessage(for: number)
    }

    private var numpad: some View {
        VStack(spacing: 8) {
            ZStack {
                // The last result shares this spot with the number being typed, as both don't fit.
                if keepOpen && typed.isEmpty { lastResult } else { typedDisplay }
            }
            .frame(height: 62)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(1...9, id: \.self) { digitKey($0) }
                Button {
                    typed = String(typed.dropLast())
                } label: {
                    key(Image(systemName: "delete.backward"), fill: Color(.tertiarySystemFill), color: .primary)
                }
                .buttonStyle(.plain)
                .disabled(typed.isEmpty)
                .accessibilityLabel("Delete")
                digitKey(0)
                Button {
                    if let number = typedNumber { call(number) }
                } label: {
                    key(Text("Call").font(.headline), fill: Color.accentColor, color: .white)
                }
                .buttonStyle(.plain)
                .disabled(typedNumber == nil || problem != nil)
                .opacity(typedNumber == nil || problem != nil ? 0.4 : 1)
            }
        }
    }

    private var typedDisplay: some View {
        VStack(spacing: 2) {
            Text(typedNumber.map { (1...75).contains($0) ? BingoColumn.label(for: $0) : "\($0)" } ?? "–")
                .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(problem == nil ? Color.primary : Color.secondary)
            Text(problem ?? " ")
                .font(.footnote)
                .foregroundStyle(.warning)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func digitKey(_ digit: Int) -> some View {
        Button {
            // Two digits at most; a third starts a new number.
            typed = typed.count >= 2 ? "\(digit)" : (typed == "0" ? "\(digit)" : typed + "\(digit)")
        } label: {
            key(Text("\(digit)").font(.system(.title2, design: .rounded).weight(.semibold)),
                fill: Color.accentColor.opacity(0.14), color: .accentColor)
        }
        .buttonStyle(.plain)
    }

    private func key(_ content: some View, fill: Color, color: Color) -> some View {
        content
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 12).fill(fill))
            .foregroundStyle(color)
    }

    private func call(_ number: Int) {
        store.applyCall(number)
        typed = ""
        if !keepOpen { dismiss() }
    }
}

/// Full-screen BINGO: the winning card with its winning squares, and a reminder to go claim it.
private struct BingoTakeover: View {
    let winners: [BingoBoard]
    let onClose: () -> Void
    @Environment(GameStore.self) private var store

    /// The numbers printed on the winning cards, to find them on the table and tell the host. Says
    /// which is whose when several cards won.
    private var cardNumbers: String? {
        let known = winners.filter { $0.cardNumber != nil }
        if winners.count == 1, let number = known.first?.cardNumber { return "Card No. \(number)" }
        return known.isEmpty ? nil : known.map { "\($0.name): No. \($0.cardNumber!)" }.joined(separator: "\n")
    }

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.16, blue: 0.29).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "star.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.yellow)
                Text("BINGO!")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(.yellow)
                VStack(spacing: 4) {
                    Text(winners.map(\.name).joined(separator: " & "))
                        .font(.title3.weight(.semibold))
                    if let cardNumbers {
                        Text(cardNumbers).monospacedDigit()
                    }
                }
                .multilineTextAlignment(.center)
                if let board = winners.first {
                    let progress = store.game.progress(for: board)
                    let marked = store.game.markedCells(on: board)
                    let usable = store.game.rule.usableCells
                    FiveByFiveGrid(showsHeader: false, spacing: 4) { cell in
                        let isWin = progress.winningCells.contains(cell)
                        if usable.contains(cell) {
                            // The square sets the size, not the text, so it matches the blank ones.
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isWin ? Color.yellow : (marked.contains(cell) ? Color.white.opacity(0.25) : Color.white.opacity(0.08)))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    Text(board[cell].map(String.init) ?? (cell.isCenter ? "FREE" : ""))
                                        .font(.system(size: cell.isCenter && board[cell] == nil ? 9 : 14, weight: .bold).monospacedDigit())
                                        .foregroundStyle(isWin ? Color.black : Color.white)
                                }
                        } else {
                            BlankCellView()
                        }
                    }
                    .frame(width: 230)
                    .accessibilityHidden(true)
                }
                Text("Go claim it now. Shout BINGO and show the host your card.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: 300)
                Button(action: onClose) {
                    Text("I claimed it")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.yellow))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                Button("Keep playing", action: onClose)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(minHeight: 44)
            }
            .padding(32)
            .foregroundStyle(.white)
        }
    }
}
