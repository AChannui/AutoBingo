# Cruise Bingo — Development Plan

Companion to `disney_cruise_bingo_project_plan.md` (the requirements). This file tracks
*how* we build it and the decisions we've made.

## Project layout

```
auto_bingo/
├── AutoBingo.xcodeproj        ← open this in Xcode
├── AutoBingo/                 ← the iPhone app (SwiftUI screens, saving state)
│   ├── AutoBingoApp.swift
│   ├── GameStore.swift
│   └── Views/…
├── dev.sh                     ← command-line helpers (test, build, run, screenshot, ocr)
└── BingoKit/                  ← Swift package
    ├── Sources/BingoKit/          ← pure bingo rules: Board, PatternShape, WinningRule, Engine, Game
    ├── Sources/BingoRecognition/  ← photo → text (Apple Vision) → ranked call guesses
    ├── Sources/bingo-ocr/         ← CLI: shows what the app reads from a photo
    └── Tests/                     ← unit tests, incl. real Vision OCR on generated images
```

The bingo rules live in `BingoKit` so they can be tested without a phone, camera or photos
(the plan's guiding principle). Later, OCR code will only *produce numbers* that flow
into the same engine.

## Decisions made (defaults — easy to change later)

| Open question | Decision for v1 |
|---|---|
| Minimum iOS | **iOS 17** (uses SwiftUI `@Observable`) |
| Confirm every call? | Yes — calls are typed/confirmed before applying |
| T-shape geometry | 3 across + 2-cell stem down from the middle (5 cells) |
| Rotations/reflections default | On for shapes; can switch to fixed |
| Overlapping placements | Each distinct placement counts separately |
| Saved custom patterns | Later (current game's custom pattern is kept) |
| Persist across restarts | Yes — current game saved as JSON on the device |
| Undo a call | Yes — undo last call, or swipe-delete any call in history |

## How winning rules work

Every rule becomes a list of **placements** (sets of cells), plus an **occurrence** requirement:

- *Five in a row* → 5 rows + 5 columns (+ 2 diagonals)
- *Columns* → one placement per selected B/I/N/G/O column
- *Shapes* (2×2, 3×2, T, blackout, custom) → every position/orientation allowed by the
  placement setting: **anywhere**, **only at selected corners**, or **exactly as drawn**
- Occurrence: **any one**, **at least N**, or **all** placements complete

A board wins when enough placements are fully marked. Marks are never stored — they
are worked out from the board numbers + called numbers + free-center setting, so undoing
a call or changing the rule mid-game is always correct.

## How reading a sheet of 6 cards works

`SheetReader` (pure logic) decides which card each number belongs to; `SheetRecognizer` does the
text recognition around it.

1. Read the whole photo and drop small numbers (tablets in the background, serial numbers).
2. Split left from right where B I N G O order, worked out from the numbers' values, fits both sides best.
3. On each side, find the rows of numbers and the three cards. The header text and "FREE" aren't
   needed, and the two sides don't have to line up.
4. Cut each card out of the full-size photo and read it again. If squares are still empty, read
   halves, then smaller bands, then single rows and columns. All the readings are combined: the number seen
   most often wins, and squares where readings disagree are marked for checking.

Cards are grouped by column, not by color: each column of 3 is one group. A card with fewer than
12 readable numbers is shown as "Not read". Any card can be fixed before adding (`SheetCardFixView`):
type over numbers, or adjust the crop and rescan just that card. A rescan keeps the earlier number,
marked for checking, in squares it can't read. `SheetPhotoTests` checks every number on the 4
reference photos, but the photos are personal and not in git, so it's skipped without them.

## Phases

- [x] **Phase 1 — Engine + tests**: board model/validation, shapes, rules, marking, win checks
- [x] **Phase 2 — Playable app (manual entry)**: type boards in, type calls in, see marks/wins,
      configure rule + free center, call history/undo, new game, auto-save
- [x] **Phase 3 — Call photo recognition**: camera/photo → Apple Vision OCR → ranked guesses
      (letter+number beats bare number, bigger text beats smaller, OCR look-alikes fixed only when
      the column range agrees) → confirmation sheet → same call flow as typing
- [x] **Phase 4 — Board photo recognition**: photo → OCR each number with its position →
      fit the grid using the fact that each number's value tells its column → place all numbers,
      drop stray text → (if needed) retry after perspective-correcting the card → pre-fill the
      board editor, doubtful squares highlighted yellow, photo kept for side-by-side checking
- [x] **Sheet photos**: one photo of 6 cards (two columns of 3) → find the cards → read each one
      up close → check screen (fix numbers or re-crop any card) → 6 boards in 2 groups.
      Confirmed working on a real iPhone
- [ ] **Phase 5 — Real-world testing** with sample photos from a cruise; tune OCR
- [ ] **Later**: game history, saved custom patterns, faster "auto-apply" call mode

## Running it

Everything works from the command line (handy over SSH):

```
./dev.sh test                  # all unit tests
./dev.sh run                   # build + launch in the iPhone simulator
./dev.sh screenshot shot.png   # see what the simulator shows
./dev.sh ocr photo.jpg         # what called number would the app read from this screen photo?
./dev.sh ocr-board card.jpg    # what 5×5 numbers would the app read from this card photo?
./dev.sh ocr-sheet sheet.jpg   # what 6 cards would the app read from this photo of a sheet?
./dev.sh demo-sheet sheet.jpg  # open the app's "Check the cards" screen with that photo + screenshot
./dev.sh demo-call photo.jpg   # open the app's "Confirm call" screen with that photo + screenshot
./dev.sh demo-board card.jpg   # scan that card into Board 1 in the app + screenshot
```

- **Tests (Terminal):** `./dev.sh test`
- **App:** open `AutoBingo.xcodeproj`, choose an iPhone simulator at the top, press ▶︎ (⌘R).
- **On your own iPhone:** select the AutoBingo target → *Signing & Capabilities* → pick your
  Apple ID team, change the bundle identifier to something unique, plug in the phone, ▶︎.
