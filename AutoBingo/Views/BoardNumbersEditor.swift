import BingoKit
import SwiftUI

/// A card's 25 numbers as text fields, for typing a card in or fixing a scan. Doubtful squares
/// are yellow until they're edited, and squares with a problem are outlined in orange.
/// Shared by the board editor and the "Check the cards" screen.
struct BoardNumbersEditor: View {
    @Binding var board: BingoBoard
    @Binding var uncertainCells: Set<Cell>
    var focus: FocusState<Cell?>.Binding

    /// Bingo cards are easiest to type column by column (B 1–15, then I 16–30, …).
    private let entryOrder: [Cell] = (0..<Cell.gridSize).flatMap { column in
        (0..<Cell.gridSize).map { row in Cell(row, column) }
    }

    var body: some View {
        let problemCells = Set(board.issues.flatMap(\.cells))
        FiveByFiveGrid(spacing: 6) { cell in
            numberField(for: cell,
                        hasProblem: problemCells.contains(cell),
                        isUncertain: uncertainCells.contains(cell))
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Next") { moveFocus() }
                Button("Done") { focus.wrappedValue = nil }
            }
        }
    }

    private func numberField(for cell: Cell, hasProblem: Bool, isUncertain: Bool) -> some View {
        ZStack {
            // The text field only responds to taps on its line of text, so the square
            // behind it focuses the field when tapped anywhere else.
            RoundedRectangle(cornerRadius: 8)
                .fill(background(for: cell, isUncertain: isUncertain))
                .contentShape(RoundedRectangle(cornerRadius: 8))
                .onTapGesture { focus.wrappedValue = cell }
            DigitsField(
                placeholder: cell.isCenter ? "FREE" : "",
                number: $board[cell],
                focus: focus,
                cell: cell,
                onEdit: { digitCount in
                    uncertainCells.remove(cell)   // the person has looked at this square now
                    // Jump to the next square once two digits are typed (use "Next" after 1–9).
                    if digitCount == 2 { moveFocus() }
                }
            )
            .padding(.horizontal, 4)
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(hasProblem ? Color.warning : .clear, lineWidth: 2)
                .allowsHitTesting(false)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func background(for cell: Cell, isUncertain: Bool) -> Color {
        if focus.wrappedValue == cell { return Color.accentColor.opacity(0.15) }
        if isUncertain { return Color.yellow.opacity(0.45) }
        return Color(.secondarySystemFill)
    }

    private func moveFocus() {
        guard let current = focus.wrappedValue, let index = entryOrder.firstIndex(of: current) else {
            focus.wrappedValue = entryOrder.first
            return
        }
        let nextIndex = entryOrder.index(after: index)
        focus.wrappedValue = nextIndex < entryOrder.endIndex ? entryOrder[nextIndex] : nil
    }
}

/// What's left to fix on a card, or "Looks good".
struct BoardIssueList: View {
    let board: BingoBoard
    /// Yellow squares still to check: "Looks good" waits until there are none.
    let hasUncertainCells: Bool

    var body: some View {
        let issues = board.issues
        if issues.isEmpty {
            if !hasUncertainCells {
                Label("Looks good", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.success)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(issues, id: \.self) { issue in
                    Label(issue.message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.warning)
                        .font(.subheadline)
                }
            }
        }
    }
}

/// One square's text field. Accepts at most two digits: anything else (letters from a
/// hardware keyboard, pasted text) is stripped out of the field as soon as it appears.
private struct DigitsField: View {
    let placeholder: String
    @Binding var number: Int?
    var focus: FocusState<Cell?>.Binding
    let cell: Cell
    /// Called after the person changes the number, with how many digits are now in the square.
    let onEdit: (Int) -> Void

    @State private var text = ""

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.numberPad)
            .autocorrectionDisabled()
            .multilineTextAlignment(.center)
            .font(.title3.monospacedDigit().weight(.semibold))
            .focused(focus, equals: cell)
            .onAppear { text = Self.display(number) }
            // The board changed from outside (scan, undo, clear): show the new number.
            .onChange(of: number) { _, newNumber in
                if Int(text) != newNumber { text = Self.display(newNumber) }
            }
            .onChange(of: text) { _, newText in
                let digits = String(newText.filter(\.isASCII).filter(\.isNumber).prefix(2))
                if digits != newText {
                    text = digits   // runs this handler again with the cleaned text
                    return
                }
                let value = Int(digits)
                guard value != number else { return }
                number = value
                if focus.wrappedValue == cell { onEdit(digits.count) }
            }
    }

    private static func display(_ number: Int?) -> String {
        number.map(String.init) ?? ""
    }
}
