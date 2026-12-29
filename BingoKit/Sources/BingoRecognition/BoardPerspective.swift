import Foundation

/// Where numbers sit on a flat board photographed at an angle.
///
/// Seen from the side, a board's far end looks smaller, so its numbers get closer together.
/// The straight-line `GridModel` can't describe that and puts the numbers at the ends of the rows
/// too far out, on top of the board's bright frame. This model can.
struct BoardPerspective: Sendable {
    /// x = (h0·l + h1·s + h2) / (h6·l + h7·s + 1), y = (h3·l + h4·s + h5) / (h6·l + h7·s + 1),
    /// where l is the letter (0–4) and s the step (0–14), both scaled to 0–1.
    private let h: [Double]

    /// Fewer numbers than this can't pin the angle down reliably.
    static let minimumPoints = 20

    /// Least-squares fit from numbers' places on the board to their places in the photo.
    static func fit(_ points: [BoxedNumber]) -> BoardPerspective? {
        guard points.count >= minimumPoints else { return nil }
        var m = [[Double]](repeating: [Double](repeating: 0, count: 9), count: 8)
        func add(_ row: [Double], equals target: Double) {
            for i in 0..<8 {
                for j in 0..<8 { m[i][j] += row[i] * row[j] }
                m[i][8] += row[i] * target
            }
        }
        for point in points {
            let (letter, step) = CalledBoardLayout.coordinates(of: point.number)
            let l = letter / 4, s = step / 14
            add([l, s, 1, 0, 0, 0, -l * point.x, -s * point.x], equals: point.x)
            add([0, 0, 0, l, s, 1, -l * point.y, -s * point.y], equals: point.y)
        }
        guard let h = solveLinear(m) else { return nil }
        let model = BoardPerspective(h: h)
        // A sensible photo never puts part of the board at or behind the camera.
        for l in [0.0, 1.0] {
            for s in [0.0, 1.0] where h[6] * l + h[7] * s + 1 < 0.2 { return nil }
        }
        return model
    }

    func position(of number: Int) -> (x: Double, y: Double) {
        let (letter, step) = CalledBoardLayout.coordinates(of: number)
        let l = letter / 4, s = step / 14
        let depth = h[6] * l + h[7] * s + 1
        return ((h[0] * l + h[1] * s + h[2]) / depth, (h[3] * l + h[4] * s + h[5]) / depth)
    }
}

/// Solves n equations in n unknowns (each row: n factors, then the result) by Gaussian
/// elimination with partial pivoting. Nil when they don't have a single answer.
func solveLinear(_ equations: [[Double]]) -> [Double]? {
    var m = equations
    let n = m.count
    for column in 0..<n {
        guard let pivot = (column..<n).max(by: { abs(m[$0][column]) < abs(m[$1][column]) }),
              abs(m[pivot][column]) > 1e-12 else { return nil }
        m.swapAt(column, pivot)
        for row in 0..<n where row != column {
            let factor = m[row][column] / m[column][column]
            for k in column...n { m[row][k] -= factor * m[column][k] }
        }
    }
    let answer = (0..<n).map { m[$0][n] / m[$0][$0] }
    return answer.allSatisfy(\.isFinite) ? answer : nil
}
