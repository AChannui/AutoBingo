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

extension SavedPattern {
    /// Common cruise bingo patterns, grouped for the picker. Placeholder: the pattern library
    /// work fills this in. Built-in patterns use fixed ids so they stay the same between launches.
    public static let cruiseLibrarySections: [CruisePatternSection] = []

    /// Every built-in pattern, in picker order.
    public static var cruiseLibrary: [SavedPattern] { cruiseLibrarySections.flatMap(\.patterns) }
}
