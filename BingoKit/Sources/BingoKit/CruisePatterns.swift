import Foundation

/// A heading in the built-in pattern library, such as "Lines" or "Letters".
public struct CruisePatternSection: Hashable, Sendable, Identifiable {
    public var title: String
    public var patterns: [SavedPattern]

    public init(title: String, patterns: [SavedPattern]) {
        self.title = title
        self.patterns = patterns
    }

    public var id: String { title }
}

/// The games cruise bingo callers announce most often, ready to pick instead of drawing them.
///
/// Each one is an ordinary `SavedPattern`, so it loads into the rule screen like a pattern the
/// player saved. The IDs are fixed so a built-in pattern keeps the same identity across launches
/// and app updates. Patterns whose name says where they go ("Letter L", "Picture frame") are
/// "exactly as drawn"; "crazy" games may be turned and flipped, as callers mean by that word.
extension SavedPattern {
    public static let cruiseLibrarySections: [CruisePatternSection] = [
        CruisePatternSection(title: "Lines", patterns: [
            builtIn(1, .fiveInARow),
            builtIn(2, WinningRule(name: "Double bingo", pattern: .line(includeDiagonals: true),
                                   occurrence: .atLeast(2))),
            builtIn(3, WinningRule(name: "Triple bingo", pattern: .line(includeDiagonals: true),
                                   occurrence: .atLeast(3))),
            builtIn(4, drawn("Four corners", ["X...X",
                                              ".....",
                                              ".....",
                                              ".....",
                                              "X...X"])),
        ]),
        CruisePatternSection(title: "Shapes", patterns: [
            builtIn(10, WinningRule(name: "Postage stamp",
                                    pattern: .shape(.square2x2, placement: .corners(Set(Corner.allCases)),
                                                    orientation: .fixed))),
            builtIn(11, WinningRule(name: "Two postage stamps",
                                    pattern: .shape(.square2x2, placement: .corners(Set(Corner.allCases)),
                                                    orientation: .fixed),
                                    occurrence: .atLeast(2))),
            builtIn(12, drawn("Picture frame", ["XXXXX",
                                                "X...X",
                                                "X...X",
                                                "X...X",
                                                "XXXXX"])),
            builtIn(13, drawn("Small picture frame", [".....",
                                                      ".XXX.",
                                                      ".X.X.",
                                                      ".XXX.",
                                                      "....."])),
            builtIn(14, drawn("Letter X", ["X...X",
                                           ".X.X.",
                                           "..X..",
                                           ".X.X.",
                                           "X...X"])),
            builtIn(15, drawn("Plus sign", ["..X..",
                                            "..X..",
                                            "XXXXX",
                                            "..X..",
                                            "..X.."])),
            builtIn(16, drawn("Diamond", ["..X..",
                                          ".X.X.",
                                          "X...X",
                                          ".X.X.",
                                          "..X.."])),
            builtIn(17, drawn("Kite", ["...XX",
                                       "...XX",
                                       "..X..",
                                       ".X...",
                                       "X...."])),
            builtIn(18, drawn("Layer cake", ["XXXXX",
                                             ".....",
                                             "XXXXX",
                                             ".....",
                                             "XXXXX"])),
        ]),
        CruisePatternSection(title: "Letters", patterns: [
            builtIn(20, drawn("Letter L", ["X....",
                                           "X....",
                                           "X....",
                                           "X....",
                                           "XXXXX"])),
            builtIn(21, drawn("Letter T", ["XXXXX",
                                           "..X..",
                                           "..X..",
                                           "..X..",
                                           "..X.."])),
            builtIn(22, drawn("Letter U", ["X...X",
                                           "X...X",
                                           "X...X",
                                           "X...X",
                                           "XXXXX"])),
            builtIn(23, drawn("Letter H", ["X...X",
                                           "X...X",
                                           "XXXXX",
                                           "X...X",
                                           "X...X"])),
            builtIn(24, drawn("Letter E", ["XXXXX",
                                           "X....",
                                           "XXXXX",
                                           "X....",
                                           "XXXXX"])),
            builtIn(25, drawn("Letter C", ["XXXXX",
                                           "X....",
                                           "X....",
                                           "X....",
                                           "XXXXX"])),
            builtIn(26, drawn("Letter N", ["X...X",
                                           "XX..X",
                                           "X.X.X",
                                           "X..XX",
                                           "X...X"])),
            builtIn(27, drawn("Letter Z", ["XXXXX",
                                           "...X.",
                                           "..X..",
                                           ".X...",
                                           "XXXXX"])),
            builtIn(28, crazy("Crazy L", ["X....",
                                          "X....",
                                          "X....",
                                          "X....",
                                          "XXXXX"])),
            builtIn(29, crazy("Crazy T", ["XXXXX",
                                          "..X..",
                                          "..X..",
                                          "..X..",
                                          "..X.."])),
        ]),
        CruisePatternSection(title: "Full card", patterns: [
            builtIn(40, .blackout),
        ]),
    ]

    /// Every built-in pattern, in picker order.
    public static var cruiseLibrary: [SavedPattern] { cruiseLibrarySections.flatMap(\.patterns) }

    // MARK: Building blocks

    /// A pattern with a fixed ID, so it stays the same pattern from one launch to the next.
    private static func builtIn(_ number: Int, _ rule: WinningRule) -> SavedPattern {
        let id = UUID(uuidString: String(format: "C0FFEE00-0000-4000-8000-%012d", number))!
        return SavedPattern(id: id, rule: rule, savedAt: Date(timeIntervalSince1970: 0))
    }

    /// Squares that must be filled exactly where they're drawn on the card.
    private static func drawn(_ name: String, _ rows: [String]) -> WinningRule {
        WinningRule(name: name,
                    pattern: .shape(PatternShape(rows: rows), placement: .exactlyAsDrawn, orientation: .fixed))
    }

    /// A shape that counts however it's turned or flipped on the card.
    private static func crazy(_ name: String, _ rows: [String]) -> WinningRule {
        WinningRule(name: name,
                    pattern: .shape(PatternShape(rows: rows), placement: .anywhere,
                                    orientation: .rotationsAndReflections))
    }
}
