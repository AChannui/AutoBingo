# AutoBingo (Cruise Bingo)

An iPhone app that keeps track of your bingo cards for you. Add your boards (type them in or
snap a photo of each card), then enter each called number (type it, or take a photo of the
caller's screen). The app marks every board, tells you how close each one is, and shouts
**BINGO** when one wins.

<img src="screenshot.png" alt="Cruise Bingo game screen" width="300">

## Features

- **Home screen**: start a game, or resume a paused one; add cards, manage patterns, and see
  recent games. Pause a game and come back to it later without ending it.
- **Play screen**: every card in play at a glance (closest to winning first), the chosen card
  big, all 75 numbers with the called ones lit, and a call bar at the bottom: camera (touch and
  hold to choose from Photos), a B-I-N-G-O pad or numpad, and Undo/Redo. Tap a number on a card
  or the 75-number board to call it. Each call says whether it hit or missed your
  cards, and **Keep open** on the keypad leaves it up between calls for fast games. The screen
  stays awake only while playing. There are different buzzes for a hit, a card that's one number
  away and a win, which also shows a full-screen BINGO reminder to go claim it.
- **Any number of boards**: save boards, group them, and choose which are in play.
- **Archive**: put away cards or whole groups you're not using, so they don't clutter Cards or New
  game. They keep their numbers, photos and groups, and can be restored at any time.
- **Board photos**: read all 25 numbers from a photo of a card using Apple Vision. Squares
  the app isn't sure about are highlighted so you can check them against the photo.
- **Sheet photos**: one photo of 6 cards (two columns of 3) becomes 6 boards in 2 groups, one
  group per column. You check the cards before they're added, and can fix any of them right
  there by typing or by adjusting the crop and rescanning just that card. Cards you already
  saved are pointed out.
- **Card numbers**: scanning also reads the small number printed in a paper card's FREE space and shows
  it with the card, during play and on the BINGO screen, so you know which paper card won. It's left
  empty if it can't be read for certain; you can type or change it. Turn it off on the Cards screen.
- **Call photos**: read the called number from a photo of the bingo screen, with a
  confirmation step before it's applied.
- **Caller's board photos**: read every lit number from a photo of the caller's full board, plus the
  newest ball if the board hasn't lit it yet, and replace the called numbers in one go. If the board
  can't be read, the app says so and reads just the one called number.
- **Winning rules**: five in a row, chosen B/I/N/G/O columns, shapes (2×2, 3×2, T, blackout
  or a custom drawn pattern) placed anywhere, at corners, or exactly as drawn, with
  "any one", "at least N" or "all" occurrences. Free center can be turned on or off.
- **Pattern library**: pick from 24 common cruise patterns (double bingo, four corners, postage
  stamp, picture frame, X, letters like L, T and U, crazy L/T, blackout), or save your own
  pattern and pick it again in a later game.
- **Only the squares that matter**: during a game, squares that can't be part of a win under the
  current rule are left blank, and a number that only lands on one counts as a miss. Columns the
  rule never uses can't be called: the keypad hides them, and the numpad and call photos refuse them.
- **Near-win hints**: shows how many squares each board still needs and highlights them
  when it's close.
- **Undo, redo and history**: undo or redo calls, or delete any call; the game saves automatically.
- **Review status**: cards show "Ready" or "N to check", and groups show "N needs review", when the
  camera wasn't sure about some squares. The flags survive a restart.
- **Favorite patterns**: star patterns to list them first; edit a pattern (or a built-in one, which
  can be restored), make copies, and remove the ones you don't use. Five in a row is always the
  default rule.
- **Past games**: starting a new game keeps the one you finished. Give it a name, add notes, and
  look back at its boards and called numbers.
- **Photos saved to your library**: every photo taken with the in-app camera is also saved,
  whole and uncropped, to the Photos app, just like a Camera app photo (asks once for
  add-only access).

## Requirements

- Xcode with the iOS 17 SDK or later (the app targets **iOS 17**)
- macOS 14 or later to run the `BingoKit` tests and the `bingo-ocr` tool

## Getting started

Open `AutoBingo.xcodeproj` in Xcode and run the **AutoBingo** scheme, or use the command line:

```bash
./dev.sh run
```

This builds the app and launches it in the iPhone 16 Pro simulator. Pick another simulator
with `SIM_NAME`, e.g. `SIM_NAME="iPhone 17" ./dev.sh run`.

## Development commands

`dev.sh` does everything without opening Xcode:

| Command | What it does |
|---|---|
| `./dev.sh test` | Run all unit tests (engine + recognition) |
| `./dev.sh build` | Build the app for the simulator |
| `./dev.sh run` | Build, install and launch in the simulator |
| `./dev.sh screenshot [out.png]` | Save a screenshot of the simulator |
| `./dev.sh photos` | Add `TestPhotos/*` to the simulator's Photos (skips ones already there) |
| `./dev.sh ocr photo.jpg ...` | Show which called number the app reads from a screen photo |
| `./dev.sh ocr-board card.jpg` | Show the 5×5 numbers the app reads from a card photo |
| `./dev.sh ocr-sheet sheet.jpg` | Show the 6 cards the app reads from one photo of a sheet |
| `./dev.sh ocr-called screen.jpg` | Show which numbers are lit on a photo of the caller's board (`OVERLAY=out.png` saves the boxes drawn on the photo) |
| `./dev.sh demo-call photo.jpg` | Launch straight into "Confirm call" for that photo and screenshot it |
| `./dev.sh demo-board card.jpg` | Launch, scan that card into Board 1, and screenshot it |
| `./dev.sh demo-bulk a.jpg b.jpg` | Launch, add a board for each card photo, and screenshot it |
| `./dev.sh demo-sheet sheet.jpg` | Launch, read that sheet of 6 cards, and screenshot the "Check the cards" screen (`FIX=1,0` also opens "Fix" for a card: side 0–1, position 0–2) |
| `./dev.sh demo-past-games [list\|detail]` | Launch with sample past games open and screenshot it |

The `demo-*` commands use debug-only launch arguments and do nothing in release builds.

## Project layout

```
AutoBingo.xcodeproj        Xcode project
AutoBingo/                 the iPhone app (SwiftUI views, game state and saving)
BingoKit/                  Swift package
├── Sources/BingoKit/          bingo rules: boards, patterns, winning rules, engine
├── Sources/BingoRecognition/  photo → Apple Vision OCR → boards and called numbers
├── Sources/bingo-ocr/         command-line tool used by ./dev.sh ocr*
└── Tests/                     unit tests, including OCR on generated images
dev.sh                     command-line helpers
```

The bingo rules live in `BingoKit` with no UI or camera code, so they can be tested on a Mac.
Photo recognition only produces numbers, which flow into the same engine as typed input.

## More docs

- [UI_DESIGN.md](UI_DESIGN.md): the UI design language: screens, layout, interaction patterns, colors and wording
- [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md): design decisions, how winning rules work, and progress by phase
