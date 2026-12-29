# Cruise Bingo UI design language

How the app looks and behaves, and why. Read this before adding or changing a screen, so new
work matches what's there. It describes the design Alex approved on 2026-12-25 ("C home + B play")
and the changes made while building it.

## 1. Principles

1. **Native iOS first.** Use system lists, navigation, sheets, toolbars, SF Symbols and semantic
   colors. Custom drawing is kept for the game itself (cards, the 1-75 board, the BINGO screen).
   Light and dark mode both follow the phone's setting.
2. **Built for a bingo room.** One hand, quick glances, often dim light. The things you need
   during a game sit at the bottom of the screen, within thumb reach, and are big.
3. **Quiet.** No sounds. A win is a long, building buzz and a full-screen message; the player still has
   to go and claim it.
4. **Photo first, typing second.** Most calls come from a photo. Typing, tapping a number and a
   photo of the caller's board are there to fill gaps, not to compete with the camera.
5. **Keep the bar clean.** Before adding a button to a crowded place, look for a home that's
   already there: a sheet the button opens, a touch-and-hold menu, or a button that only shows
   up when it's useful.
6. **Show what needs a look.** Anything the camera wasn't sure about is flagged, and the flag
   travels up: square → card ("2 to check") → group ("1 needs review").
7. **Nothing is lost by accident.** Deleting and ending a game always ask first. Undo and Redo
   cover calls. Ending a game saves it to Past games.

## 2. Typical use

Design for these numbers unless a screen says otherwise: **3 cards in play** and **about 12
saved** per cruise. Calls start with a photo of the screen; later in the game a mix of typing
and another photo catches anything missed.

## 3. Screens and navigation

```
Home (NavigationStack)
├── New game ──Start──▶ Play (full screen) ──Pause──▶ back to Home
├── Cards ──▶ Card editor, Group editor, Archived cards
├── Patterns ──▶ Pattern detail (sheet) ──▶ Edit pattern (sheet)
└── Past games ("See all") ──▶ Past game detail
```

| Screen | File | What it's for |
|---|---|---|
| Home | `HomeView` | Start a game, or resume / end the paused one. Add cards and Patterns tiles. The 3 most recent past games with "See all". |
| Play | `PlayView` | The game. Opens full screen. The only screen that keeps the phone awake. |
| New game | `NewGameView` | Pick groups or single cards, then the rule, then Start. |
| Cards | `CardsView` | Sheet of 6, single cards, groups and every card, each with its status. |
| Archived cards | `ArchivedCardsView` | Cards and groups put away, each with Restore. Reached from the bottom of Cards, only when something is archived. |
| Group editor | `GroupEditorView` | Rename, tick cards in or out, play it, archive it, delete it. |
| Card editor | `BoardEditorView` (in `BoardSetupView.swift`) | Scan or type one card, check yellow squares. |
| Patterns | `PatternsView` | Favorites, My patterns, the cruise library, removed patterns. Also the "Choose from Patterns" picker. |
| Rule editor | `RuleSetupView` | Every winning-rule option. Game mode (Done) or pattern mode (name + Save). |
| Past games | `PastGamesView` | Finished games grouped by day. |

`GameView`, `BoardSetupView` (the old Boards list) and `CallEntryView` are no longer reached from
the app. `BoardEditorView`, `BoardStatusLabel` and `PendingPhoto` in those files are still used.

### Game lifecycle

- **Start** (`store.startGame`) finishes any game that has calls (so it's kept in Past games),
  then sets the cards, rule and free center.
- **Pause** just closes the play screen. The game stays current; Home shows a "Game paused" card
  with **Resume game** and **End this game**. There's only ever one paused game.
- **End** asks first, then `store.endGame()` saves it to Past games. The cards stay picked for
  next time.
- `store.gameInProgress` decides which card Home shows and survives a restart.

## 4. Layout patterns

### Home
- Large title "Cruise Bingo", a one-line summary ("12 saved cards in 4 groups").
- A **hero card**: deep navy (`#0A294A`) with white text, an uppercase eyebrow ("NEXT GAME" or
  "GAME PAUSED"), a title, one line of detail, and a full-width **yellow button**
  (`#F5B800`, black text). This is the only place the cruise colors are used outside the BINGO
  screen.
- Two equal **tiles** (icon, title, one-line description) on `secondarySystemGroupedBackground`.
- Past games as an inset rounded list.

### Play screen, top to bottom
1. Toolbar: **Pause** (icon + word) on the left, a small "Screen stays awake" chip in the middle,
   **End** in red on the right.
2. The **rule chip**: "Five in a row · free center ›". Tap to change the rule mid-game.
3. **Mini boards**, 3 across, sorted closest to winning first. Each shows name, "N to go" (orange
   at 1, green "BINGO") and its marks. Tap one to show it big. Orange outline = a square it still
   needs.
4. The **big card** of the selected board (`BoardCardView`), with its card number ("No. 68478") in grey
   beside the name.
   Squares no way of winning can use are left **blank** (an empty gap, `BlankCellView`) here, on the
   mini boards and on the BINGO screen. They come from `WinningRule.usableCells`, so changing the
   rule updates them. The card editor, scan checks and Past games always show every number.
5. The **1-75 board**: 5 rows of 15, without the rows the rule never uses (one with called numbers
   stays, dimmed). Called numbers are filled with the accent color, the last
   call is inverted (primary fill).
6. The **call bar**, pinned to the bottom on a `.bar` background:
   `Last call I-22 | [Undo | Redo] | keypad | (camera)`.
   - The camera button is the biggest thing on screen (68 pt, accent fill, white icon).
   - Undo and Redo share one capsule in the usual order and never move. Redo is greyed out until
     something is undone; Undo is greyed out with no calls.
   - A one-line result sits above the bar: a green **Hit!** ("Hit! I-22 is on Board 1 and Board 3")
     or a grey **Miss** ("Miss: N-37 isn't on your cards", or
     "isn't on a square you need" when it's only on blank squares). Undo and other messages are plain text.

### Lists and forms
- Grouped `List` with section headers and a footer sentence that explains the section.
- Action buttons that belong to a section sit in a clear row at full width, not as list rows:
  a prominent (filled) primary button and a bordered secondary button side by side.
  Paired rows must line up: the **Sheet of 6** and **Single cards** rows use labels of the same
  length ("Scan a sheet" / "Scan cards") and the same "Photos" secondary button, so the widths match.
  Extra actions in the section ("Type one in") are full-width bordered buttons below.
- Status sits on the trailing side of a row (see section 6).

### Sheets
- Medium detent for quick tasks (pattern detail), about 62% for the call keypad, large when
  editing. "Done" is the confirmation action; destructive actions are red and last.

## 5. Interaction patterns

### Calling numbers (in order of how often they're used)
1. **Tap the camera** to photograph the screen. Every photo call is confirmed before it's applied.
2. **Touch and hold the camera** for "Take photo" / "Choose from Photos".
3. **Tap a number** on the big card or the 1-75 board to call it. Called numbers don't respond.
4. **Keypad** (grid button) opens a sheet with two styles, remembered between games:
   - **B-I-N-G-O**: pick a column, tap the number. Letters the rule never uses aren't listed. Called numbers are struck through.
   - **Numpad**: type the digits, see "I-22", tap Call. Numbers over 75 or already called are
     refused with a short reason, and so are numbers from a letter the rule
     never uses ("N-37 not allowed: N isn't used this game").
   - **Keep open** (top left, off by default, remembered) leaves the keypad up after each call for
     fast games. The hit or miss line and an Undo button then show in the keypad too. A bingo
     still closes it, so the BINGO screen is never covered.
   - Below either: "Missed some? Scan the board" (photo of the caller's board) and a Photos button.
5. **Undo / Redo** in the call bar. Redo clears when a new number is called.

### Confirmations
- Use `confirmationDialog` for delete and end, **attached to the button or row that was tapped**,
  never to the whole screen, so on iPhone it pops up right next to your finger.
- Title is a question naming the thing ("Delete Board 5?"); the message says what's kept or lost.
- No confirmation for things Undo can take back (calls).

### Card numbers
- The number printed in a paper card's FREE space is its own field, not part of the name, so cards can
  still be renamed. It shows as "No. 68478" in the Cards list, scan checks, play and Past games, and can be
  typed over in the card editor and Fix.
- A missing number isn't something to review: it's never yellow and doesn't change "Ready".
- **Read card numbers** on the Cards screen (on by default) only affects scanning. Saved numbers stay.

### Archiving
- Swipe left on a card or group in Cards, or use the button in its editor. Archived cards are left out
  of Cards, groups, New game and the counts on Home, and are never in play.
- A group is hidden once all its cards are archived, and comes back when any of them is restored.
- It's easy to undo, so it only asks first when it would take a card out of a game that's still going.

### Winning
- When a board wins, a full-screen navy **BINGO takeover**: yellow star and "BINGO!", the board
  name and its card number ("Card No. 68478", if known), the card with winning squares in yellow, "Go claim it now. Shout BINGO and show the host
  your card.", a yellow **I claimed it** button and a plain **Keep playing**.
- Haptic only, no sound. Closing it marks those winners as seen so it doesn't come back for the
  same win. If the win is undone (a mistyped number), a later win on that card shows again.

### Buzzes
Each one feels different, so it can be told apart without looking (`GameHaptics`):
- **Hit**: one light tap. A miss doesn't buzz.
- **One away**: a double knock, once, when a card gets to one number from winning.
- **Bingo**: a drumroll, three thumps and a long fading rumble, about 2 seconds.
Only the biggest one plays for a call, and Undo is silent.

### Screen awake
- `isIdleTimerDisabled` is on only while the play screen is open, and off again on Pause, End or
  leaving. Nowhere else keeps the phone awake.

## 6. Status and review

| Where | Ready | Needs a look |
|---|---|---|
| Square | normal | yellow fill (camera wasn't sure), red for impossible/duplicate |
| Card row | green ✓ "Ready" | orange ⚠ "N to check" (`BoardStatusLabel`) |
| Group row | green ✓ "Ready" | orange ⚠ "N needs review" (`GroupReviewBadge`) |
| New game group button | — | "1 card needs review" under the group name |
| Group editor | — | banner: "Check Board 5 (2 squares) before you play…" |

- `store.reviewCount(for:)` counts empty squares, problems and unsure squares once each.
- Unsure squares are saved on the phone (`UncheckedSquares`), so the flags survive a restart.
- The card editor's **These are right** button clears a card's yellow squares. "Looks good" only
  shows once none are left.

## 7. Patterns

- Order everywhere: **Favorites** (star), **My patterns**, then the cruise library sections.
  Removed built-ins are listed last with **Bring back**.
- Tiles: a small pattern picture (`PatternThumbnail`), the name, a yellow star in the corner for
  favorites, an orange **EDITED** tag for a changed built-in, and an accent outline for the
  pattern currently picked.
- Detail sheet: picture and rule summary, Favorite toggle, **Edit** (changes the original; the
  default), **Make a copy** (secondary), **Restore cruise original** for an edited built-in, and
  **Remove from list** (built-in) or **Delete pattern** (own).
- **Five in a row** is the rule every new game starts with. It can be starred or copied but not
  edited or removed.
- New game rule list: Five in a row, then favorites, then anything picked through "Choose from
  Patterns…" or made with "New rule…" (which has every option of the rule editor and saves to My
  patterns).

## 8. Visual tokens

### Color
| Use | Token |
|---|---|
| Interactive, called numbers, selected | `Color.accentColor` (system blue) |
| Good news: ready, winner, playing | `.success` (deep green in light mode, system green in dark) |
| White text on green | `.successFill` |
| Needs a look, near-win | `.warning` (deep orange in light mode, system orange in dark) |
| Destructive | system red (`role: .destructive`) |
| Page background | `systemGroupedBackground` |
| Cards, tiles, rows | `secondarySystemGroupedBackground` |
| Empty squares, secondary buttons | `tertiarySystemFill` |
| Hero card, BINGO screen | navy `#0A294A` |
| Hero button, BINGO highlight | yellow `#F5B800` / `.yellow` |

Don't use stock `.green` or `.orange` for text: they're too faint in light mode. Use `.success`
and `.warning` from `Support/StatusColors.swift`.

### Type
- System font throughout; SF Rounded for numbers that matter (last call, keypad, BINGO).
- Monospaced digits wherever numbers change in place.
- Last call 34 pt heavy rounded; BINGO 52 pt black rounded; section titles `.title3.bold`.

### Shape and spacing
- Corner radius: 20 hero card, 16 cards and tiles, 14 mini boards and big buttons, 12 keys,
  9 card chips, 2–6 grid squares.
- Page padding 16; spacing between blocks 12–14; inside cards 12–20.
- Minimum tap target 44 pt; call bar buttons 48 pt; camera 68 pt.

### Icons (SF Symbols)
camera.fill (scan/call), photo.on.rectangle (Photos), circle.grid.3x3.fill (keypad),
arrow.uturn.backward / forward (undo / redo), tablecells (caller's board), keyboard (type in),
folder.badge.plus (new group), star / star.fill (favorite), exclamationmark.triangle.fill
(needs review), checkmark.circle.fill (ready), pause.fill, sun.max (screen awake).

## 9. Writing

- Plain, short sentences in the second person: "Pick a group, or tap single cards."
- Say "card" in the interface (not "board"), "call" for a number read out, "pattern" for a saved
  rule.
- Button labels are verbs: Start game, Resume game, Scan a sheet, Type one in, Make a copy.
- Counts read naturally: "1 card needs review", "3 cards", "2 to go".
- Every section that isn't obvious gets a one-sentence footer.

## 10. Accessibility

- Every icon-only button has an `accessibilityLabel` (and a hint where there's a hidden gesture,
  such as touch and hold on the camera).
- Selected things add `.isSelected`; status reads as words, not just color.
- Colors meet contrast in both modes (see `StatusColors`).
- Grids that are only pictures are hidden from VoiceOver; tappable ones (1-75 board) expose each
  number.

## 11. Screenshots and demo launch

Debug builds accept launch arguments to open a screen with sample data:
`-demoPastGames list` (sample store) plus `-demoScreen play|keypad|newGame|cards|archived|patterns|pastGames`.
`-keypadStyle Numpad` opens the keypad on the numpad. `-demoRule "Letter X"` (a cruise pattern) or
`-demoRule B,O` (any of those columns) sets the sample game's rule.
