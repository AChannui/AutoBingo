import BingoKit
import SwiftUI

/// The editable choices behind a `WinningRule`, in the shape the settings screen needs.
struct RuleDraft {
    enum Kind: String, CaseIterable, Identifiable {
        case fiveInARow, columns, square2x2, rectangle3x2, tShape, blackout, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .fiveInARow: "Five in a row"
            case .columns: "Column(s)"
            case .square2x2: "2×2 square"
            case .rectangle3x2: "3×2 rectangle"
            case .tShape: "T shape"
            case .blackout: "Blackout"
            case .custom: "Custom pattern"
            }
        }
        var isShape: Bool { ![.fiveInARow, .columns, .blackout].contains(self) }
    }

    enum PlacementKind: String, CaseIterable, Identifiable {
        case anywhere, corners, exactlyAsDrawn
        var id: String { rawValue }
        var title: String {
            switch self {
            case .anywhere: "Anywhere"
            case .corners: "Corners"
            case .exactlyAsDrawn: "As drawn"
            }
        }
    }

    enum OccurrenceKind: String, CaseIterable, Identifiable {
        case any, atLeast, all
        var id: String { rawValue }
        var title: String {
            switch self {
            case .any: "Any one"
            case .atLeast: "At least…"
            case .all: "All"
            }
        }
    }

    var kind: Kind = .fiveInARow
    var includeDiagonals = true
    var columns: Set<BingoColumn> = [.b]
    var customShape = PatternShape([])
    var placementKind: PlacementKind = .anywhere
    var corners: Set<Corner> = Set(Corner.allCases)
    var orientation: Orientation = .rotationsAndReflections
    var occurrenceKind: OccurrenceKind = .any
    var atLeastCount = 2
    /// The rule these choices were loaded from (the game's, or a saved or library pattern). While the
    /// pattern and count are unchanged, the rule keeps that name, so "Picture frame" doesn't turn
    /// into "Custom pattern" just by opening this screen.
    var sourceRule: WinningRule?

    var shape: PatternShape {
        switch kind {
        case .square2x2: .square2x2
        case .rectangle3x2: .rectangle3x2
        case .tShape: .tShape
        case .blackout: .fullCard
        default: customShape
        }
    }

    var rule: WinningRule {
        var rule = unnamedRule
        if let sourceRule, sourceRule.pattern == rule.pattern, sourceRule.occurrence == rule.occurrence {
            rule.name = sourceRule.name
        }
        return rule
    }

    /// The rule for the current choices, with a name made from them.
    private var unnamedRule: WinningRule {
        let occurrence: Occurrence = switch occurrenceKind {
        case .any: .any
        case .atLeast: .atLeast(atLeastCount)
        case .all: .all
        }
        switch kind {
        case .fiveInARow:
            return WinningRule(name: kind.title, pattern: .line(includeDiagonals: includeDiagonals), occurrence: occurrence)
        case .columns:
            let letters = columns.sorted().map(\.letter).joined(separator: ", ")
            let name = columns.count == 1 ? "\(letters) column" : "\(letters) columns"
            return WinningRule(name: name, pattern: .columns(columns), occurrence: occurrence)
        case .blackout:
            return .blackout
        case .square2x2, .rectangle3x2, .tShape, .custom:
            let placement: Placement = switch placementKind {
            case .anywhere: .anywhere
            case .corners: .corners(corners)
            case .exactlyAsDrawn: .exactlyAsDrawn
            }
            return WinningRule(
                name: kind.title,
                pattern: .shape(shape, placement: placement, orientation: orientation),
                occurrence: occurrence
            )
        }
    }

    init() {}

    /// Rebuild the editable choices from a saved rule.
    init(rule: WinningRule) {
        sourceRule = rule
        switch rule.occurrence {
        case .any: occurrenceKind = .any
        case .atLeast(let n): occurrenceKind = .atLeast; atLeastCount = n
        case .all: occurrenceKind = .all
        }
        switch rule.pattern {
        case .line(let diagonals):
            kind = .fiveInARow
            includeDiagonals = diagonals
        case .columns(let selected):
            kind = .columns
            columns = selected
        case .shape(let shape, let placement, let orientation):
            self.orientation = orientation
            switch placement {
            case .anywhere: placementKind = .anywhere
            case .corners(let selected): placementKind = .corners; corners = selected
            case .exactlyAsDrawn: placementKind = .exactlyAsDrawn
            }
            switch shape {
            case .fullCard where placement == .exactlyAsDrawn: kind = .blackout
            case .square2x2: kind = .square2x2
            case .rectangle3x2: kind = .rectangle3x2
            case .tShape: kind = .tShape
            default: kind = .custom; customShape = shape
            }
        }
    }
}

/// Choose the winning pattern, where it can appear, how many times, and the free center.
/// The same screen also makes and edits saved patterns (`Mode.pattern`), with a name field and
/// Save in place of the game's free-center switch.
struct RuleSetupView: View {
    enum Mode {
        /// Edit the current game's rule (the original use).
        case gameRule
        /// Make or edit a named pattern. `onSave` returns false to keep the screen open,
        /// for example when the name is taken.
        case pattern(title: String, initial: WinningRule, onSave: (WinningRule) -> Bool)
    }

    var mode: Mode = .gameRule

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = RuleDraft()
    @State private var name = ""
    @State private var nameRefused = false

    private var isPatternMode: Bool {
        if case .pattern = mode { return true }
        return false
    }

    private var title: String {
        if case .pattern(let title, _, _) = mode { return title }
        return "Winning rule"
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    @State private var freeCenter = true
    @State private var showingSave = false
    @State private var showingReplace = false
    @State private var saveName = ""
    /// The screen loads the game's rule only the first time it appears. `onAppear` runs again when
    /// coming back from the pattern list, and reloading then would throw away the pattern just picked.
    @State private var hasLoaded = false

    var body: some View {
        let rule = draft.rule
        let total = rule.placements.count
        let required = rule.occurrence.requiredCount(outOf: total)

        NavigationStack {
                        Form {
                if isPatternMode {
                    Section {
                        TextField("Name", text: $name)
                            .font(.title3.weight(.semibold))
                            .onChange(of: name) { nameRefused = false }
                    } header: {
                        Text("Name")
                    } footer: {
                        if nameRefused {
                            Text("Another of your patterns already has that name.")
                                .foregroundStyle(.warning)
                        }
                    }
                } else {
                    Section {
                        Toggle("Free center square", isOn: $freeCenter)
                    } footer: {
                        Text("When on, the center starts marked. When off, it's marked only when its number is called.")
                    }
                }

                Section("Pattern") {
                    NavigationLink {
                        PatternPickerView(current: rule) { picked in
                            draft = RuleDraft(rule: picked)
                            if isPatternMode { name = picked.name }
                        }
                    } label: {
                        currentPatternRow(rule)
                    }
                    Picker("Pattern", selection: $draft.kind) {
                        ForEach(RuleDraft.Kind.allCases) { Text($0.title).tag($0) }
                    }
                    patternOptions
                }

                if draft.kind.isShape {
                    placementSection
                }

                if total > 1 || draft.occurrenceKind != .any {
                    occurrenceSection(total: total)
                }

                Section {
                    summary(total: total, required: required)
                }

                                if !isPatternMode {
                    saveSection(rule: rule, canSave: total > 0 && required <= total)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                                ToolbarItem(placement: .confirmationAction) {
                    if case .pattern(_, _, let onSave) = mode {
                        Button("Save") {
                            var named = rule
                            named.name = trimmedName
                            if onSave(named) { dismiss() } else { nameRefused = true }
                        }
                        .disabled(total == 0 || required > total || trimmedName.isEmpty)
                    } else {
                        Button("Done") {
                            store.game.rule = rule
                            store.game.freeCenter = freeCenter
                            dismiss()
                        }
                        .disabled(total == 0 || required > total)
                    }
                }
            }
            .onAppear {
                guard !hasLoaded else { return }
                                hasLoaded = true
                if case .pattern(_, let initial, _) = mode {
                    draft = RuleDraft(rule: initial)
                    name = initial.name
                } else {
                    draft = RuleDraft(rule: store.game.rule)
                    freeCenter = store.game.freeCenter
                }
            }
            .alert("Save pattern", isPresented: $showingSave) {
                TextField("Name", text: $saveName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { trySave(rule) }
                    .disabled(saveName.trimmingCharacters(in: .whitespaces).isEmpty)
            } message: {
                Text("Saved patterns stay on this phone for later games, under Saved and cruise patterns.")
            }
            .alert("Replace “\(saveName.trimmingCharacters(in: .whitespaces))”?", isPresented: $showingReplace) {
                Button("Cancel", role: .cancel) {}
                Button("Replace") { save(rule) }
            } message: {
                Text("You already have a saved pattern with this name. Saving replaces it with this one.")
            }
        }
    }

    // MARK: Saving

    private func saveSection(rule: WinningRule, canSave: Bool) -> some View {
        Section {
            if let saved = store.savedPatterns.pattern(matching: rule) {
                Label("Saved as “\(saved.name)”", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            Button("Save this pattern…", systemImage: "square.and.arrow.down") {
                // Suggest the pattern's own name, unless it's only the generic "Custom pattern".
                saveName = rule.name == RuleDraft.Kind.custom.title ? "" : rule.name
                showingSave = true
            }
            .disabled(!canSave)
        } footer: {
            Text("Keep this rule to pick again in later games.")
        }
    }

    /// Saves, or asks first if the name belongs to a different saved pattern.
    private func trySave(_ rule: WinningRule) {
        if let existing = store.savedPatterns.pattern(named: saveName),
           existing.rule.pattern != rule.pattern || existing.rule.occurrence != rule.occurrence {
            showingReplace = true
        } else {
            save(rule)
        }
    }

    private func save(_ rule: WinningRule) {
        var named = rule
        named.name = saveName
        let saved = store.savedPatterns.save(named)
        // The game picks up the saved name when Done is tapped.
        draft.sourceRule = saved.rule
    }

    // MARK: Sections

    /// The pattern being set up, by name and picture, so it's clear what a pick from the list loaded.
    /// Changing the shape below turns the name into "Custom pattern" until it's saved.
    private func currentPatternRow(_ rule: WinningRule) -> some View {
        HStack(spacing: 12) {
            PatternThumbnail(rule: rule)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name)
                    .font(.headline)
                Text("Choose a saved or cruise pattern")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Pattern: \(rule.name)")
        .accessibilityHint("Opens saved and cruise patterns")
    }

    @ViewBuilder
    private var patternOptions: some View {
        switch draft.kind {
        case .fiveInARow:
            Toggle("Include diagonals", isOn: $draft.includeDiagonals)
        case .columns:
            HStack {
                ForEach(BingoColumn.allCases) { column in
                    let selected = draft.columns.contains(column)
                    Button {
                        if selected { draft.columns.remove(column) } else { draft.columns.insert(column) }
                    } label: {
                        Text(column.letter)
                            .font(.title3.weight(.heavy))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(selected ? Color.accentColor : Color(.tertiarySystemFill)))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        case .blackout:
            Text("Every square on the card must be marked.")
                .foregroundStyle(.secondary)
        case .square2x2, .rectangle3x2, .tShape, .custom:
            VStack(alignment: .leading, spacing: 8) {
                PatternEditorGrid(cells: draft.shape.cells) { cell in
                    // Editing a preset turns it into a custom pattern starting from that preset.
                    var shape = draft.shape
                    shape.toggle(cell)
                    draft.customShape = shape
                    draft.kind = .custom
                }
                .frame(maxWidth: 260)
                .frame(maxWidth: .infinity)
                Text(draft.placementKind == .exactlyAsDrawn
                     ? "Tap squares to draw the exact squares needed."
                     : "Tap squares to draw the shape. Its position here doesn't matter.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var placementSection: some View {
        Section("Where it can appear") {
            Picker("Placement", selection: $draft.placementKind) {
                ForEach(RuleDraft.PlacementKind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            if draft.placementKind == .corners {
                ForEach(Corner.allCases) { corner in
                    Toggle(corner.title, isOn: Binding(
                        get: { draft.corners.contains(corner) },
                        set: { isOn in
                            if isOn { draft.corners.insert(corner) } else { draft.corners.remove(corner) }
                        }
                    ))
                }
            }

            if draft.placementKind != .exactlyAsDrawn {
                Picker("Orientation", selection: $draft.orientation) {
                    ForEach(Orientation.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private func occurrenceSection(total: Int) -> some View {
        Section("To win, complete") {
            Picker("Occurrences", selection: $draft.occurrenceKind) {
                ForEach(RuleDraft.OccurrenceKind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            if draft.occurrenceKind == .atLeast {
                Stepper("At least \(draft.atLeastCount)", value: $draft.atLeastCount, in: 2...max(2, total))
            }
        }
    }

    @ViewBuilder
    private func summary(total: Int, required: Int) -> some View {
        if total == 0 {
            Label("Nothing to match yet — choose at least one column, corner or square.",
                  systemImage: "exclamationmark.triangle")
                .foregroundStyle(.warning)
        } else if required > total {
            Label("Needs \(required) but only \(total) placement\(total == 1 ? " is" : "s are") possible.",
                  systemImage: "exclamationmark.triangle")
                .foregroundStyle(.warning)
        } else {
            Text("\(total) possible placement\(total == 1 ? "" : "s") on a card · need \(required) to win")
                .foregroundStyle(.secondary)
        }
    }
}

/// A tappable 5×5 grid for drawing a pattern.
struct PatternEditorGrid: View {
    let cells: Set<Cell>
    let onTap: (Cell) -> Void

    var body: some View {
        FiveByFiveGrid { cell in
            let isOn = cells.contains(cell)
            RoundedRectangle(cornerRadius: 6)
                .fill(isOn ? Color.accentColor : Color(.tertiarySystemFill))
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if cell.isCenter && !isOn {
                        Text("★").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { onTap(cell) }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Row \(cell.row + 1), column \(cell.column + 1)\(isOn ? ", selected" : "")")
        }
    }
}

#Preview("Light") {
    RuleSetupView()
        .environment(GameStore.preview)
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    RuleSetupView()
        .environment(GameStore.preview)
        .preferredColorScheme(.dark)
}
