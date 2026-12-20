import Foundation

/// A winning rule kept for later games: either one the person saved, or one from the built-in
/// cruise library. It's just a named `WinningRule` with an id, so a saved pattern brings back
/// everything about the rule: the shape, where it can appear, turning and flipping, and how many
/// times it's needed.
public struct SavedPattern: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var rule: WinningRule
    public var savedAt: Date

    public init(id: UUID = UUID(), rule: WinningRule, savedAt: Date = Date()) {
        self.id = id
        self.rule = rule
        self.savedAt = savedAt
    }

    public var name: String { rule.name }
}

/// The person's own saved patterns, in the order shown (newest first). Pure logic for the app's
/// pattern store, kept here so it can be tested.
public struct SavedPatternList: Codable, Hashable, Sendable {
    public private(set) var patterns: [SavedPattern]

    public init(patterns: [SavedPattern] = []) {
        self.patterns = patterns
    }

    /// The saved pattern with this name, ignoring case and surrounding spaces.
    public func pattern(named name: String) -> SavedPattern? {
        let key = Self.key(name)
        return patterns.first { Self.key($0.name) == key }
    }

    /// The saved pattern with exactly this rule's pattern and occurrence, whatever its name.
    public func pattern(matching rule: WinningRule) -> SavedPattern? {
        patterns.first { $0.rule.pattern == rule.pattern && $0.rule.occurrence == rule.occurrence }
    }

    /// Saves a rule under its name. Saving again with a name already used replaces that pattern
    /// (keeping its id), so "Save" after a tweak updates it instead of making a near-duplicate.
    @discardableResult
    public mutating func save(_ rule: WinningRule, at date: Date = Date()) -> SavedPattern {
        var rule = rule
        rule.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = patterns.firstIndex(where: { Self.key($0.name) == Self.key(rule.name) }) {
            patterns[index].rule = rule
            patterns[index].savedAt = date
            let updated = patterns.remove(at: index)
            patterns.insert(updated, at: 0)
            return updated
        }
        let pattern = SavedPattern(rule: rule, savedAt: date)
        patterns.insert(pattern, at: 0)
        return pattern
    }

    public mutating func remove(id: UUID) {
        patterns.removeAll { $0.id == id }
    }

    /// Renames a saved pattern. Refuses an empty name or one another saved pattern already has,
    /// so names stay unique and saving by name always finds the right one.
    @discardableResult
    public mutating func rename(id: UUID, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = patterns.firstIndex(where: { $0.id == id }) else { return false }
        if let other = pattern(named: trimmed), other.id != id { return false }
        patterns[index].rule.name = trimmed
        return true
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
