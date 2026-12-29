import BingoKit
import SwiftUI

/// A board during play: its name, how close it is to winning, and the marked grid.
struct BoardCardView: View {
    let board: BingoBoard
    let marked: Set<Cell>
    let progress: RuleProgress
    let lastCall: Int?
    /// Squares to show; the rest are left blank. The play screen passes the ones the rule can use.
    var visibleCells = Set(Cell.all)
    /// When set, tapping a number that isn't called yet calls it (play screen only).
    var onCall: ((Int) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(board.name)
                    .font(.headline)
                if let cardNumber = board.cardNumber {
                    Text("No. \(cardNumber)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                status
            }

            FiveByFiveGrid { cell in
                let playCell = PlayCellView(
                    number: board[cell],
                    isCenter: cell.isCenter,
                    isMarked: marked.contains(cell),
                    isWinning: progress.isWinner && progress.winningCells.contains(cell),
                    isNeeded: !board.isEmpty && progress.highlightCells.contains(cell),
                    isLastCall: lastCall != nil && board[cell] == lastCall
                )
                if !visibleCells.contains(cell) {
                    BlankCellView()
                } else if let onCall, let number = board[cell], !marked.contains(cell) {
                    Button { onCall(number) } label: { playCell }
                        .buttonStyle(.plain)
                        .accessibilityHint("Calls this number")
                } else {
                    playCell
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(progress.isWinner ? Color.success : .clear, lineWidth: 3)
        )
    }

    @ViewBuilder
    private var status: some View {
        if board.isEmpty {
            Label("Not set up", systemImage: "exclamationmark.circle")
                .foregroundStyle(.warning)
        } else if progress.isWinner {
            Label("BINGO!", systemImage: "star.fill")
                .font(.headline)
                .foregroundStyle(.success)
        } else if progress.requiredPlacements > progress.totalPlacements {
            Text("Rule can't be met")
                .foregroundStyle(.secondary)
        } else {
            Text(progress.cellsAway == 1 ? "1 to go" : "\(progress.cellsAway) to go")
                .foregroundStyle(progress.cellsAway <= 1 ? Color.warning : Color.secondary)
                .fontWeight(progress.cellsAway <= 1 ? .bold : .regular)
        }
    }
}
