import BingoKit
import CoreGraphics
import Foundation

/// One bingo number found in a photo of the caller's board, with where it is.
/// Coordinates are fractions of the photo: x from the left edge, y from the TOP edge.
public struct BoxedNumber: Hashable, Sendable {
    public var number: Int
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(number: Int, x: Double, y: Double, width: Double = 0.02, height: Double = 0.02) {
        self.number = number
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Where each of the 75 numbers sits on a caller's board ("flashboard"), the big table of
/// every number that lights up as it's called.
///
/// Boards come laid out either way round — five tall columns (B I N G O across the top, 15 rows),
/// or five long rows (B I N G O down the side, 15 columns). Either way, number n sits at
/// letter = (n − 1) / 15 and step = (n − 1) % 15, so one straight-line model
///   x = a0 + a1·letter + a2·step,   y = b0 + b1·letter + b2·step
/// covers both layouts (and tilted or angled photos) without needing to know which it is.
public struct CalledBoardLayout: Sendable {
    let model: GridModel
    /// Follows the board more closely than `model` when the photo was taken at an angle.
    let perspective: BoardPerspective?
    /// The numbers whose text was found where the model expects them.
    public let found: [Int: BoxedNumber]
    /// Typical size of a number's text, used for numbers the text reader missed.
    public let typicalWidth: Double
    public let typicalHeight: Double

    /// Fewer than this many numbers in the right places and it isn't a caller's board
    /// (a single ball on screen, a bingo card, prize amounts…).
    public static let minimumFound = 20
    /// How far (in steps between numbers) text may sit from its expected spot.
    static let tolerance = 0.35

    static func coordinates(of number: Int) -> (letter: Double, step: Double) {
        (Double((number - 1) / 15), Double((number - 1) % 15))
    }

    /// Finds the board among all the numbers in the photo. Numbers elsewhere in the picture —
    /// on the player's own cards, the big called ball, prize amounts — don't fit the board's
    /// pattern and are ignored.
    public static func fit(_ numbers: [BoxedNumber]) -> CalledBoardLayout? {
        let candidates = numbers.filter { BingoColumn.validNumbers.contains($0.number) }
        guard candidates.count >= minimumFound else { return nil }

        // Try models made from three numbers at a time and keep the one most numbers agree with
        // (RANSAC). Seeded, so the same photo always reads the same way.
        var random = SeededRandom(seed: 0x5EED)
        var bestInliers: [BoxedNumber] = []
        for _ in 0..<4000 {
            let sample = (0..<3).map { _ in candidates[random.next(below: candidates.count)] }
            guard Set(sample.map(\.number)).count == 3,
                  let model = GridModel.fit(points: sample),
                  model.isUsable
            else { continue }
            let inliers = self.inliers(candidates, model: model)
            if inliers.count > bestInliers.count { bestInliers = inliers }
        }
        guard bestInliers.count >= minimumFound else { return nil }

        // Refine using every agreeing number, then collect them once more with the better model.
        guard let refined = GridModel.fit(points: bestInliers), refined.isUsable else { return nil }
        let final = inliers(candidates, model: refined)
        guard final.count >= minimumFound,
              Set(final.map { Int(coordinates(of: $0.number).letter) }).count >= 3
        else { return nil }

        let model = GridModel.fit(points: final) ?? refined
        // At an angle, numbers at the far ends sit too far from the straight-line model's spots to
        // have been accepted. Now that the angle is roughly known, look for them again.
        var accepted = final
        var perspective = BoardPerspective.fit(accepted)
        for _ in 0..<4 {
            guard let current = perspective else { break }
            let next = inliers(candidates) { point in
                let expected = current.position(of: point.number)
                return model.steps(x: point.x - expected.x, y: point.y - expected.y)
            }
            guard next.count >= accepted.count, let better = BoardPerspective.fit(next) else { break }
            let settled = next.count == accepted.count
            accepted = next
            perspective = better
            if settled { break }
        }

        let found = Dictionary(uniqueKeysWithValues: accepted.map { ($0.number, $0) })
        return CalledBoardLayout(
            model: model,
            perspective: perspective,
            found: found,
            // Text boxes can come back nearly as wide as the gap to the next number, which is wide
            // enough to touch the board's frame. The digits themselves fill about half the gap.
            typicalWidth: min(median(found.values.map(\.width)), model.spacing.across * 0.55),
            typicalHeight: min(median(found.values.map(\.height)), model.spacing.down * 0.55)
        )
    }

    private static func inliers(_ numbers: [BoxedNumber], model: GridModel) -> [BoxedNumber] {
        inliers(numbers, error: model.error(for:))
    }

    /// Numbers within tolerance of their expected spots, at most one per number: the closest.
    private static func inliers(_ numbers: [BoxedNumber], error: (BoxedNumber) -> Double) -> [BoxedNumber] {
        var best: [Int: (BoxedNumber, Double)] = [:]
        for number in numbers {
            let error = error(number)
            guard error <= tolerance else { continue }
            if let existing = best[number.number], existing.1 <= error { continue }
            best[number.number] = (number, error)
        }
        return best.values.map(\.0).sorted { $0.number < $1.number }
    }

    /// The box to look at for this number.
    ///
    /// The text reader's own boxes are loose: they can take in part of the next number or the
    /// board's bright frame. So every number gets the same size of box, placed by the board's
    /// pattern, with the number's own text (if it was read) counting most towards the position.
    public func box(for number: Int) -> (x: Double, y: Double, width: Double, height: Double) {
        // Lenses and curved screens bend the board a little, so nudge the guess by how far off
        // the nearest numbers that were actually read turned out to be.
        let (x, y) = expectedPosition(of: number)
        let (dx, dy) = nearbyCorrection(for: number)
        return (x + dx, y + dy, typicalWidth, typicalHeight)
    }

    private func expectedPosition(of number: Int) -> (x: Double, y: Double) {
        if let perspective { return perspective.position(of: number) }
        let (letter, step) = Self.coordinates(of: number)
        return model.position(column: letter, row: step)
    }

    /// Average of the expected positions' misses at the closest read numbers, closer ones
    /// counting more.
    private func nearbyCorrection(for number: Int) -> (Double, Double) {
        let (letter, step) = Self.coordinates(of: number)
        let nearest = found.values
            .map { seen -> (BoxedNumber, Double) in
                let (seenLetter, seenStep) = Self.coordinates(of: seen.number)
                // A letter apart is a bigger jump than a step apart on every board we've seen.
                let distance = (pow((seenLetter - letter) * 2, 2) + pow(seenStep - step, 2)).squareRoot()
                return (seen, distance)
            }
            .sorted { ($0.1, $0.0.number) < ($1.1, $1.0.number) }
            .prefix(6)
        var totalWeight = 0.0, dx = 0.0, dy = 0.0
        for (seen, distance) in nearest {
            let expected = expectedPosition(of: seen.number)
            let weight = 1 / (distance * distance + 0.5)
            dx += (seen.x - expected.x) * weight
            dy += (seen.y - expected.y) * weight
            totalWeight += weight
        }
        return totalWeight > 0 ? (dx / totalWeight, dy / totalWeight) : (0, 0)
    }

    /// The part of the photo the board covers (fractions, origin top-left), with a margin
    /// of one number's spacing all round.
    public var region: CGRect {
        let corners = [(-1.0, -1.0), (5.0, -1.0), (-1.0, 15.0), (5.0, 15.0)]
            .map { model.position(column: $0.0, row: $0.1) }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    /// Whether the board runs in five tall columns (true) or five long rows (false).
    public var isVertical: Bool {
        // A step down the list of numbers moves mostly vertically on a tall-column board.
        abs(model.b.2) > abs(model.a.2)
    }
}

/// Splits the 75 numbers into called and not called from how bright each one looks.
///
/// Every caller's board we've seen shows called numbers lit up (bright white or coloured) and
/// the rest dimmed. But the light on the screen isn't even: stage lights and the photo's darker
/// corners change how bright the same grey looks from one end of the board to the other, often
/// by more than the difference between lit and dim. So brightness is modelled as
///   (a smooth surface across the board) + (one fixed step up for lit numbers)
/// and the numbers are sorted into whichever lit/dim split fits that best. If the best step is
/// small, or no bigger than the leftover noise, nothing is lit: that's a board before the first call.
public enum CalledBoardClassifier {
    public struct Result: Hashable, Sendable {
        public var called: Set<Int>
        /// Numbers about halfway between dim and lit.
        public var uncertain: Set<Int>
        /// The step from dim to lit compared with the leftover noise.
        public var separation: Double
        /// Whether the answer can be trusted, including "nothing is lit".
        public var isClear: Bool
    }

    /// A step from dim to lit smaller than this (brightness runs 0–1) is just uneven light.
    /// The test photos with numbers called measure 0.10 or more.
    static let minimumStep = 0.05
    /// Separation needed to trust the split. The test photos and altered copies of them measure
    /// 8.7 or more with numbers called, and 5 or less for the blank board.
    static let minimumSeparation = 6.0
    /// With nothing lit, brightness should follow a smooth surface to within this.
    static let evenBoardNoise = 0.03
    /// How far from halfway (as a fraction of the step) still counts as uncertain.
    static let uncertainMargin = 0.15
    /// A lit number's strokes stand out from the background at least this much as strongly as a
    /// typical lit number's. A spotlight on a dim number brightens its background too, so it doesn't.
    static let minimumContrast = 0.5

    /// - Parameters:
    ///   - brightness: how bright each number's strokes are, 0–1.
    ///   - contrast: how much each number's strokes stand out from what's behind them, 0–1.
    public static func classify(_ brightness: [Int: Double], contrast: [Int: Double]? = nil) -> Result {
        let numbers = brightness.keys.sorted()
        guard numbers.count >= 20 else {
            return Result(called: [], uncertain: Set(numbers), separation: 0, isClear: false)
        }
        let contrast = contrast ?? brightness
        guard let even = Fit(brightness, lit: []) else {
            return Result(called: [], uncertain: Set(numbers), separation: 0, isClear: false)
        }
        let nothingLit = Result(called: [], uncertain: [], separation: 0, isClear: even.noise < evenBoardNoise)

        // Improve each of several first guesses until it settles, and keep the best-fitting one.
        let overSurface = brightness.reduce(into: [Int: Double]()) { $0[$1.key] = $1.value - even.surface[$1.key]! }
        let brightestFirst = numbers.sorted { (overSurface[$0]!, $0) > (overSurface[$1]!, $1) }
        var guesses = [brightness, overSurface, contrast].map(brighterGroup)
        guesses += [1, 2, 4, 8].map { Set(brightestFirst.prefix($0)) }
        guard var best = guesses.compactMap({ settle($0, brightness) }).min(by: { $0.noise < $1.noise }) else {
            return nothingLit
        }

        // Drop spotlit dim numbers, then measure the step again without them.
        let typical = median(best.lit.map { contrast[$0] ?? 0 })
        let spotlit = best.lit.filter { (contrast[$0] ?? 0) < typical * minimumContrast }
        if !spotlit.isEmpty {
            let rest = brightness.filter { !spotlit.contains($0.key) }
            guard let refit = Fit(rest, lit: best.lit.subtracting(spotlit)), refit.step > 0 else { return nothingLit }
            best = refit
        }

        guard best.step >= minimumStep else { return nothingLit }
        let separation = best.noise > 0 ? best.step / best.noise : .infinity
        let uncertain = best.surface.keys.filter {
            abs((brightness[$0]! - best.surface[$0]!) / best.step - 0.5) < uncertainMargin
        }
        // No real split, and even light explains the brightness just as well.
        if separation < minimumSeparation && nothingLit.isClear { return nothingLit }
        return Result(called: best.lit, uncertain: Set(uncertain), separation: separation,
                      isClear: separation >= minimumSeparation)
    }

    /// Re-sorts numbers by whether they're over halfway up the step until nothing changes.
    private static func settle(_ guess: Set<Int>, _ brightness: [Int: Double]) -> Fit? {
        guard var fit = Fit(brightness, lit: guess), fit.step > 0 else { return nil }
        for _ in 0..<30 {
            let lit = Set(brightness.filter { $0.value - fit.surface[$0.key]! > fit.step / 2 }.keys)
            guard lit != fit.lit, !lit.isEmpty else { break }
            guard let next = Fit(brightness, lit: lit), next.step > 0 else { return nil }
            fit = next
        }
        return fit
    }

    /// The brighter side of the split that separates the values best (Otsu's method).
    private static func brighterGroup(_ values: [Int: Double]) -> Set<Int> {
        let sorted = values.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
        let total = sorted.reduce(0) { $0 + $1.value }
        var lowSum = 0.0, bestSplit = 1, bestScore = -1.0
        for split in 1..<sorted.count {
            lowSum += sorted[split - 1].value
            let low = Double(split), high = Double(sorted.count - split)
            let gap = (total - lowSum) / high - lowSum / low
            if low * high * gap * gap > bestScore {
                bestScore = low * high * gap * gap
                bestSplit = split
            }
        }
        return Set(sorted[bestSplit...].map(\.key))
    }

    /// Least-squares fit of a smooth surface plus one step for the `lit` numbers.
    private struct Fit {
        let lit: Set<Int>
        /// How bright each number would look if it were dim.
        let surface: [Int: Double]
        let step: Double
        /// Typical (root mean square) miss.
        let noise: Double

        init?(_ brightness: [Int: Double], lit: Set<Int>) {
            let hasStep = !lit.isEmpty
            let size = hasStep ? 7 : 6
            func features(_ number: Int) -> [Double] {
                let (letter, step) = CalledBoardLayout.coordinates(of: number)
                let l = letter / 2 - 1, s = step / 7 - 1   // both −1…1
                return [1, l, s, l * l, l * s, s * s] + (hasStep ? [lit.contains(number) ? 1 : 0] : [])
            }
            var m = [[Double]](repeating: [Double](repeating: 0, count: size + 1), count: size)
            for (number, value) in brightness.sorted(by: { $0.key < $1.key }) {
                let row = features(number)
                for i in 0..<size {
                    for j in 0..<size { m[i][j] += row[i] * row[j] }
                    m[i][size] += row[i] * value
                }
            }
            // A touch of damping, so it still has an answer when every number is in one group.
            for i in 0..<size { m[i][i] += 1e-6 }
            guard let answer = solveLinear(m) else { return nil }

            self.lit = lit
            step = hasStep ? answer[6] : 0
            var surface: [Int: Double] = [:]
            var squares = 0.0
            for (number, value) in brightness {
                let base = zip(features(number).prefix(6), answer).reduce(0) { $0 + $1.0 * $1.1 }
                surface[number] = base
                let miss = value - base - (lit.contains(number) ? step : 0)
                squares += miss * miss
            }
            self.surface = surface
            noise = (squares / Double(brightness.count)).squareRoot()
        }
    }
}

// MARK: - Helpers

extension GridModel {
    /// Exact or least-squares fit from numbers' board coordinates to their photo positions.
    static func fit(points: [BoxedNumber]) -> GridModel? {
        guard points.count >= 3 else { return nil }
        let features = points.map { point -> (Double, Double, Double) in
            let (letter, step) = CalledBoardLayout.coordinates(of: point.number)
            return (1, letter, step)
        }
        guard let a = leastSquares(features, points.map(\.x)),
              let b = leastSquares(features, points.map(\.y)),
              a.0.isFinite, a.1.isFinite, a.2.isFinite, b.0.isFinite, b.1.isFinite, b.2.isFinite
        else { return nil }
        return GridModel(a: a, b: b)
    }

    func position(column: Double, row: Double) -> (x: Double, y: Double) {
        (a.0 + a.1 * column + a.2 * row, b.0 + b.1 * column + b.2 * row)
    }

    /// Distance, in steps between neighbouring numbers, from where the model expects this number.
    func error(for point: BoxedNumber) -> Double {
        guard let (column, row) = gridPosition(x: point.x, y: point.y) else { return .infinity }
        let (letter, step) = CalledBoardLayout.coordinates(of: point.number)
        return max(abs(column - letter), abs(row - step))
    }

    /// How many steps between neighbouring numbers a distance in the photo is.
    func steps(x: Double, y: Double) -> Double {
        guard let (column, row) = gridPosition(x: a.0 + x, y: b.0 + y) else { return .infinity }
        return max(abs(column), abs(row))
    }

    /// Gaps between neighbouring numbers across and down the photo, whichever way the board runs.
    var spacing: (across: Double, down: Double) {
        (max(abs(a.1), abs(a.2)), max(abs(b.1), abs(b.2)))
    }

    /// Rules out models that squash the board to almost nothing or make it bigger than the photo.
    var isUsable: Bool {
        let letterSpacing = (a.1 * a.1 + b.1 * b.1).squareRoot()
        let stepSpacing = (a.2 * a.2 + b.2 * b.2).squareRoot()
        return letterSpacing > 0.005 && stepSpacing > 0.002
            && letterSpacing * 4 < 1.5 && stepSpacing * 14 < 1.5
    }
}

/// Small deterministic random generator (SplitMix64).
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(below bound: Int) -> Int { Int(next() % UInt64(bound)) }
}

func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted[sorted.count / 2]
}
