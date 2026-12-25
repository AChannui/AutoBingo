import Foundation

/// The person's choices about the whole pattern library, kept beside their own saved patterns:
/// favorites, cruise patterns they removed from the list, and cruise patterns they edited.
///
/// Built-in patterns themselves never change in code. An edit to one is stored here as a
/// replacement rule under the built-in's id, so "Restore the cruise original" only has to forget it.
extension SavedPattern {
    /// Five in a row, the rule every new game starts with. It can't be edited, removed or hidden,
    /// so the default can't change by accident; people copy it instead.
    public static let defaultPatternID = UUID(uuidString: "C0FFEE00-0000-4000-8000-000000000001")!

    public var isDefault: Bool { id == Self.defaultPatternID }
}

extension SavedPatternList {
    /// Whether this id belongs to a cruise library pattern rather than one the person made.
    public func isBuiltIn(_ id: UUID) -> Bool {
        SavedPattern.cruiseLibrary.contains { $0.id == id }
    }

    /// Whether a cruise pattern has been changed from the original.
    public func isEdited(_ id: UUID) -> Bool { builtInEdits[id] != nil }

    public func isFavorite(_ id: UUID) -> Bool { favoriteIDs.contains(id) }

    public func isHidden(_ id: UUID) -> Bool { hiddenBuiltInIDs.contains(id) }

    /// Any pattern by id, own or built-in, with the person's edit applied. Hidden ones are included,
    /// so a rule already in use still has its name and picture.
    public func pattern(id: UUID) -> SavedPattern? {
        if let own = patterns.first(where: { $0.id == id }) { return own }
        return SavedPattern.cruiseLibrary.first { $0.id == id }.map(applyingEdit)
    }

    /// The cruise library as the person sees it: edits applied, removed patterns left out.
    public var librarySections: [CruisePatternSection] {
        SavedPattern.cruiseLibrarySections.map { section in
            CruisePatternSection(
                title: section.title,
                patterns: section.patterns.filter { !hiddenBuiltInIDs.contains($0.id) }.map(applyingEdit)
            )
        }
        .filter { !$0.patterns.isEmpty }
    }

    /// Cruise patterns the person removed from the list, so they can bring them back.
    public var hiddenBuiltIns: [SavedPattern] {
        SavedPattern.cruiseLibrary.filter { hiddenBuiltInIDs.contains($0.id) }.map(applyingEdit)
    }

    /// Favorites in the order they were starred, skipping any that no longer exist or are hidden.
    public var favorites: [SavedPattern] {
        favoriteIDs.compactMap { id in
            hiddenBuiltInIDs.contains(id) ? nil : pattern(id: id)
        }
    }

    public mutating func setFavorite(_ id: UUID, _ isFavorite: Bool) {
        favoriteIDs.removeAll { $0 == id }
        if isFavorite, pattern(id: id) != nil { favoriteIDs.append(id) }
    }

    /// Changes a pattern in place, keeping its id, favorite star and place in the list.
    /// For a cruise pattern the change is stored as an edit that can be undone with
    /// `restoreBuiltIn`. Refuses the default pattern, and a name another of the person's own
    /// patterns already has.
    @discardableResult
    public mutating func update(id: UUID, rule: WinningRule) -> Bool {
        guard id != SavedPattern.defaultPatternID else { return false }
        var rule = rule
        rule.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rule.name.isEmpty else { return false }
        if let original = SavedPattern.cruiseLibrary.first(where: { $0.id == id }) {
            builtInEdits[id] = rule == original.rule ? nil : rule
            return true
        }
        guard let index = patterns.firstIndex(where: { $0.id == id }) else { return false }
        if let other = pattern(named: rule.name), other.id != id { return false }
        patterns[index].rule = rule
        return true
    }

    /// Puts a cruise pattern back the way it shipped.
    public mutating func restoreBuiltIn(_ id: UUID) {
        builtInEdits[id] = nil
    }

    /// Saves a copy of any pattern as one of the person's own, named "… copy" (or "… copy 2" and so on).
    @discardableResult
    public mutating func copy(id: UUID, at date: Date = Date()) -> SavedPattern? {
        guard let source = pattern(id: id) else { return nil }
        var rule = source.rule
        rule.name = uniqueName(startingWith: "\(source.name) copy")
        return save(rule, at: date)
    }

    /// Deletes one of the person's own patterns, or takes a cruise pattern off the list
    /// (it can be brought back with `showBuiltIn`). The default pattern can't be removed.
    public mutating func removeFromLibrary(id: UUID) {
        guard id != SavedPattern.defaultPatternID else { return }
        if isBuiltIn(id) {
            hiddenBuiltInIDs.insert(id)
        } else {
            remove(id: id)
        }
        favoriteIDs.removeAll { $0 == id }
    }

    public mutating func showBuiltIn(_ id: UUID) {
        hiddenBuiltInIDs.remove(id)
    }

    private func applyingEdit(_ pattern: SavedPattern) -> SavedPattern {
        guard let edit = builtInEdits[pattern.id] else { return pattern }
        var edited = pattern
        edited.rule = edit
        return edited
    }

    private func uniqueName(startingWith base: String) -> String {
        if pattern(named: base) == nil { return base }
        var number = 2
        while pattern(named: "\(base) \(number)") != nil { number += 1 }
        return "\(base) \(number)"
    }
}
