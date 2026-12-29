# AutoBingo (Cruise Bingo): project context and handoff

Read this first if you're a new chat, agent or developer picking up the project. It says where
everything is, how work gets done, what's finished and what's next.

Last checked against the code: 2026-12-29. Everything described here is on `main`, except card numbers
(branch `free-space-number`).

Other docs: [README.md](README.md) (features and commands) and [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md)
(design decisions, how rules and sheet reading work). Section 8 below lists where the app differs from
the original requirements on purpose.

## 1. What this is

An iPhone app for playing paper bingo on a cruise. You add your cards (by photo or typing), then enter
each called number (typed, or from a photo of the caller's screen). The app marks every board, shows
how close each one is and announces BINGO. Everything runs on the phone, with no server or account.

- Swift and SwiftUI, iOS 17 or later, iPhone only, portrait only. Text recognition is Apple Vision.
- The app's name on the phone is "Cruise Bingo". The project, scheme and target are `AutoBingo`.
- There are no third-party dependencies.

## 2. Where things live

| What | Where |
|---|---|
| Repo on Alex's Mac | `~/PersonalProjects/AutoBingo` |
| GitHub | https://github.com/AChannui/AutoBingo (**public**; don't commit anything private) |
| Branch | `main`; all changes are made on feature branches |
| Open branches | `free-space-number` (card numbers). Merged branches are deleted |
| To-do / feature list | Claude doc, not in the repo: https://claude.ai/artifact/WTcqLxCxzKTzytLz3NDHma ("Cruise Bingo feature ideas and todo list"). Tick items there when they're done |
| Test photos | `TestPhotos/` on the Mac only (28 photos: 14 older ones, and `IMG_0007` to `IMG_0020` of the stage screen from a cruise). Git ignores them because they're large, show other passengers and may contain location data |

Expected uncommitted changes: `AutoBingo.xcodeproj/project.pbxproj` always shows as modified, because
Alex's signing team is set there (see section 4).

### Layout

```
AutoBingo.xcodeproj            Xcode project (new files under AutoBingo/ are picked up automatically)
AutoBingo/                     the iPhone app
├── AutoBingoApp.swift         entry point
├── GameStore.swift            the one app-wide state object; saves after every change
├── Support/                   helpers that aren't screens
│   ├── CardNumber.swift         the "Read card numbers" setting and the card number field
│   ├── StatusColors.swift       .success / .warning colors readable in light and dark mode
│   ├── BoardPhotoStore.swift    CroppedPhoto, and each board's photo saved on the phone
│   ├── PhotoLibrarySaver.swift  saves camera photos to the Photos app
│   ├── GameHaptics.swift        the hit, one-away and bingo buzzes
│   ├── DemoLaunch.swift         debug-only launch switches used by dev.sh
│   └── UIImage+Vision.swift     pixels and rotation for Vision
└── Views/
    ├── HomeView                 first screen: start/resume/end a game, Cards, Patterns, recent games
    ├── PlayView                 game screen (mini boards, big card, 1-75 board, call bar, keypad, BINGO)
    ├── NewGameView              pick groups/cards and the rule, then start
    ├── CardsView                sheet of 6, single cards, groups and all cards with status
    ├── ArchivedCardsView        archived cards and groups, with Restore; also the shared Archive button
    ├── PatternsView             favorites, My patterns, cruise library, pattern detail actions
    ├── CallConfirmationView, CalledBoardReviewView, CallHistoryView
    ├── BoardSetupView           BoardEditorView, BoardStatusLabel, FullPhotoView (old Boards list unused)
    ├── GameView, CallEntryView  old game screen, no longer reached (kept; PendingPhoto lives in CallEntryView)
    ├── BoardNumbersEditor       5×5 typing grid shared by the board editor and Fix screen
    ├── BoardCardView, BoardGridView, GroupEditorView, RuleSetupView
    ├── PatternPickerView        saved and cruise patterns to load into RuleSetupView
    ├── PastGamesView, PastGameDetailView    finished games; the detail screen edits name and notes
    ├── BulkScanButtons, PhotoCaptureButtons, CameraPicker, PhotoCropView
    └── SheetReviewView, SheetCardFixView    "Check the cards" and "Fix" for a sheet of 6
BingoKit/                      Swift package, runs and tests on a Mac
├── Sources/BingoKit/            rules: Cell, BingoBoard, BoardGroup, PatternShape, WinningRule,
│                                BingoEngine, BingoGame, CallParser, SavedPattern, PastGame,
│                                CruisePatterns (the built-in pattern library)
├── Sources/BingoRecognition/    photo → numbers (see section 3)
├── Sources/bingo-ocr/           command-line tool behind ./dev.sh ocr*
└── Tests/                       BingoKitTests and BingoRecognitionTests
dev.sh                         build, test, run and OCR commands
```

## 3. Architecture

`BingoKit` holds the rules with no UI or camera code. `BingoRecognition` turns photos into numbers.
The app shows screens and keeps one `GameStore`, which wraps a `BingoGame` value. Photos only ever
produce numbers, which go through the same engine as typed input. Marks and wins are never stored:
they're worked out from the boards, the calls and the rule, so undo and rule changes are always right.

Recognition is split into a Vision step and a pure, testable step:

| Photo of | Vision step | Pure step |
|---|---|---|
| The called number | `CallRecognizer` | `CallTextInterpreter` |
| One card | `BoardRecognizer` | `BoardGridReader` |
| The number in a card's FREE square | `CardNumberRecognizer` | `CardNumberReader` |
| A sheet of 6 paper cards | `SheetRecognizer` | `SheetReader`, then `BoardGridReader` |
| The caller's full board | `CalledBoardRecognizer` | `CalledBoardReader.swift` (`CalledBoardLayout`, `CalledBoardClassifier`) |

Saved on the phone, in the app's Documents folder: `current-game.json` (all boards, groups, calls and
the rule), `saved-patterns.json` (the person's saved patterns, kept apart so a new game never loses
them), `past-games.json` (finished games with names and notes) and `board-photos/` (one photo and crop per board).

### How the sheet scan works

- `SheetReader` drops small text, splits left from right by the order numbers must run in (B I N G O),
  then finds the rows and the three cards on each side. It doesn't need the header or the word FREE.
- `SheetRecognizer` reads the whole photo, then each card again close up. If squares are still empty it
  tries halves, bands, single rows and single columns. The number seen most often wins, and squares
  where readings disagree are marked for checking.
- `SheetRecognizer.readOneCard` is the rescan used by the Fix screen. `BoardReading.fillingGaps` keeps
  the earlier number, marked for checking, where a rescan finds nothing.
- Known weak spot: Vision sometimes skips a lone single digit, usually in the B column.

### How the card number is read

- Once a card's grid is known, `CardNumberRecognizer` reads its FREE square five times, cut, sized and
  shaded differently. `CardNumberReader` accepts 4 to 8 digits, and only if no two looks disagree.
- Vision can be fully confident about a wrong digit: `IMG_3841`'s last card (67289) reads as 87289 in most
  looks. Don't switch to a majority vote or trust its confidence.
- On a sheet, a number that breaks the even steps the other cards follow (+10 across, +250 down) is dropped.
- On the 24 cards in the 4 sheet photos: 23 read on the Mac, 22 in the simulator, none wrong. Blurry
  photos give no number. Tablet cards have theirs below the card, which isn't read.
- It's saved as `BingoBoard.cardNumber`, a string (it may start with 0), nil for older cards.

### How the caller's board is read

- `CalledBoardLayout` finds the 75 numbers' spots from the ones Vision reads. `BoardPerspective` allows
  for the photo's angle, so numbers that weren't read don't land on the board's bright frame.
- `CalledBoardClassifier` compares how bright each number's strokes are, allowing for uneven light across
  the screen, and can decide that nothing is lit. Contrast is only used to rule out spotlit dim numbers.
- The stage screen shows a new ball, and adds it to "Count", a moment before the board lights it. The
  reading reports it as `unlitBall`, and `calledIncludingBall` adds it when the count agrees.
- If no board is found, `CallConfirmationView` reads one number instead and says that's what it did.
- Vision reads differently in the simulator than on the Mac, so check photos in both.
- Known limits: motion blur (`IMG_0011`) and very faint photos (`IMG_5744`, `IMG_5745`) find no board.

## 4. Build, test and run

Use `dev.sh` from the repo root. Last checked with Xcode 27.2.

| Command | What it does |
|---|---|
| `./dev.sh test` | All tests. 153 pass: 93 rules, 60 recognition (about 60 seconds for recognition) |
| `./dev.sh build` / `run` | Build, or build and launch, in the simulator (iPhone 16 Pro unless `SIM_NAME` is set) |
| `./dev.sh screenshot [out.png]` | Save a picture of the simulator |
| `./dev.sh photos` | Add `TestPhotos/` to the simulator's Photos |
| `./dev.sh ocr` / `ocr-board` / `ocr-sheet` / `ocr-called <photo>` | Print what the app would read from a photo |
| `./dev.sh demo-call` / `demo-board` / `demo-bulk` / `demo-sheet <photo>` | Open the app on that photo and take a screenshot. `FIX=1,0 ./dev.sh demo-sheet …` also opens Fix for one card (side 0–1, position 0–2) |

- The tests in `SheetPhotoTests` need four of the test photos (`IMG_2347`, `IMG_2348`, `IMG_3840`,
  `IMG_3841`) and are skipped without them. `CalledBoardPhotoTests` does the same with 13 stage screen
  photos (`IMG_0007` to `IMG_0020`, without the blurred `IMG_0011`).
- To run the two test targets side by side, build once with `swift build --build-tests` in `BingoKit`,
  then use `swift test --skip-build --filter BingoKitTests` and `--filter BingoRecognitionTests`.
- Running several OCR processes at once made Vision fail one time. Run `bingo-ocr` one at a time.
- The app has no UI tests. Screens are checked with the `demo-*` commands and by Alex on the phone.

### Installing on Alex's iPhone

1. Open `AutoBingo.xcodeproj` in Xcode, choose the AutoBingo scheme and the iPhone, and press Run (⌘R).
2. Signing is automatic with Alex's team. `DEVELOPMENT_TEAM` is set in `project.pbxproj` on this Mac
   and is left uncommitted on purpose. **Never commit that line**: stage files by name, not `git add -A`.
3. The bundle ID is `com.example.AutoBingo`. Changing it makes a separate app with none of the
   saved boards.
4. The signing profile lasts 7 days, as with a free Apple ID. After that the app won't open until it's
   run from Xcode again. Installing over the top normally keeps the boards; deleting the app loses
   them.

## 5. Patterns and conventions

**Where code goes**
- Rules and anything that can be plain logic go in `BingoKit`, with tests. App helpers go in
  `AutoBingo/Support`. Roughly one main view per file in `Views`.
- New photo features keep the split between a Vision `…Recognizer` and a pure `…Reader` or `…Interpreter`.

**Data**
- Model types are values: `Codable` (if saved), `Hashable`, `Sendable`. Derive, don't store.
- Saved games must keep loading. Decode new saved fields with `decodeIfPresent` and a default, and add
  a test with the old format.
- Default names are "Board N" and "Group N", from `nextBoardName()` and `nextGroupName()`.
- Newly scanned boards are saved but not put in play.

**App**
- One `GameStore`, passed with `.environment`. Previews use `GameStore.preview`.
- Text recognition runs off the main thread, and bulk scans run one after another.
- Never trust OCR blindly: calls are confirmed, doubtful squares are yellow, and each board keeps its
  photo so it can be re-cropped and rescanned.
- Text in the app is plain and friendly. Show numbers with `BingoColumn.label(for:)` ("G-54").

**Working style**
- Doc comments explain why, in plain English.
- Everything should be checkable from `dev.sh`, with a `bingo-ocr` mode and a `DemoLaunch` switch for
  new photo features.
- Run `./dev.sh test` before and after a change. After a feature, update `README.md`,
  `DEVELOPMENT_PLAN.md`, this file and the to-do doc.

## 6. How work is usually done

1. Alex asks for something in a Claude chat or project. Cloud chats can read and edit a copy of the
   code, but can't build the app. Building, testing, committing and pushing happen on the Mac.
2. Work on a branch off `main`, run the tests and look at the screens in the simulator.
3. Alex builds that branch to the iPhone and tries it.
4. **Ask Alex before committing or pushing.** Merge to `main` and push only once Alex says it works.

Git details:
- Commit author: `AChannui <124748461+AChannui@users.noreply.github.com>`.
- Agents haven't been given permission to delete files here. If a git command leaves a `.lock` file in
  `.git`, and no git command is running, move it into `.git/stale-locks/` instead of deleting it.
- Don't create git worktrees from the cloud or device VM: they record a `/sessions/...` path, so git
  on the Mac thinks the branch is still checked out and Alex can't switch to it. Commit with plumbing
  (temp index, `commit-tree`, `update-ref`) in the main folder instead.
- Don't leave edits for another branch uncommitted in Alex's folder: `git switch` refuses even when
  they match the target. To move the folder onto a branch whose files already match, use
  `git symbolic-ref HEAD refs/heads/<branch>` and then `git reset -- <files>`.
- Tapping through the simulator needs Alex to approve access on the Mac. If there's no answer, use the
  `demo-*` screenshots and say what wasn't tested.

## 7. Current status

Phases 1 to 4, sheet scanning, past games and the UI overhaul are done and on `main`.

| Feature | Key files |
|---|---|
| Any number of boards, in or out of play, with groups and bulk delete | `BingoGame`, `BoardGroup`, `BoardSetupView`, `GroupEditorView` |
| Winning rules: lines, columns, shapes, custom drawing, "at least N" | `WinningRule`, `PatternShape`, `BingoEngine`, `RuleSetupView` |
| Calls: typing, duplicate check, undo, history for this game | `CallParser`, `CallEntryView`, `CallHistoryView` |
| Call from a photo, always confirmed | `CallRecognizer`, `CallConfirmationView` |
| Replace all calls from a photo of the caller's board | `CalledBoardRecognizer`, `CalledBoardReviewView` |
| Blank and nearly blank boards read correctly, the newest ball is included, and the app says so when it could only read one number | `CalledBoardClassifier`, `BoardPerspective`, `CallConfirmationView` |
| Scan one card, or many one after another | `BoardRecognizer`, `BulkScanButtons`, `BoardEditorView` |
| Scan sheet of 6 | `SheetReader`, `SheetRecognizer`, `SheetReviewView`, `SheetCardFixView` |
| Card number from the FREE square, shown with the card and on the BINGO screen | `CardNumberRecognizer`, `CardNumberReader`, `CardNumber.swift` |
| Camera photos also saved to the Photos app | `PhotoLibrarySaver`, `CameraPicker` |
| Highlight the squares needed when a board is close | `BingoEngine`, `BoardCardView` |
| Built-in library of 24 cruise patterns (lines, postage stamp, picture frame, X, letters, crazy L/T, blackout) | `CruisePatterns`, `PatternPickerView` |
| Save your own patterns and pick them again in later games | `SavedPattern`, `GameStore.savedPatterns`, `RuleSetupView` |
| Past games: recorded by `GameStore.finishGame`, with a name and notes | `PastGame`, `PastGamesView`, `PastGameDetailView` |
| Light and dark mode | `StatusColors` |
| UI overhaul: Home, Play, New game, Cards, Patterns, pause/resume, BINGO takeover, screen awake while playing, numpad, tap-to-call, redo. See `UI_DESIGN.md` | `HomeView`, `PlayView`, `NewGameView`, `CardsView`, `PatternsView` |
| Favorites, edit originals, copies, hide/restore built-ins; Five in a row always the default | `PatternLibrary`, `SavedPatternList` |
| Squares the rule can't use are left blank during play, and a number that only lands on one is a miss | `WinningRule.usableCells`, `BoardCardView`, `PlayView` |
| Only letters the rule uses can be called, on the keypad, numpad, 1-75 board and single-call photos. A photo of the full board still applies every number it shows | `BingoGame.callableColumns`, `GameStore.notAllowedMessage` |
| Archive cards and groups, and restore them. A group is archived when all its cards are; that's worked out, not stored | `BingoGame.archivedBoardIDs`, `ArchivedCardsView`, `CardsView` |
| Review status for cards and groups, saved across restarts | `GameStore.reviewCount`, `UncheckedSquares` |

**Scan sheet of 6:** one photo of paper cards, two columns of 3, becomes 6 boards in 2 groups. Each
column of 3 is a group, decided by position and not color. "Check the cards" shows each card beside
its photo, where you can type over numbers, or adjust the crop and rescan one card, before saving.
Cards already saved start unticked. All 24 cards in the 4 reference photos read correctly, and Alex
confirmed it works on the phone. Cards on a bingo tablet's screen aren't supported, because they're cut
off and many games hide numbers. (Photos of the caller's board on a tablet do work.)

## 8. Decisions that differ from the original requirements

- Any number of boards, not three.
- The current game is saved as JSON on the phone. Finished games are kept in a separate file.
- The T shape is 3 across plus a 2-square stem (5 squares).
- Rotations and reflections are on by default for shapes.
- Overlapping placements each count separately.
- Every call is confirmed before it's applied.

## 9. What's next

The to-do doc has the full list; this is its "Now" section, less what's finished:
- Turn the rest of the older test photos into regression tests. Done for the 4 sheet photos and
  13 stage photos.
- Read very faint and motion-blurred photos of the stage screen (`IMG_5744`, `IMG_5745`, `IMG_0011`).
  Uneven light and angled shots are handled.
- Play a full practice game on the iPhone.
- Add an app icon (the icon set is empty).

After that: auto-apply for confident calls.

Pattern ideas not built yet (the original plan leaves them for later): rules that combine two patterns
(such as a line and a postage stamp), and placement limited to an area other than the corners.

Known gap: `DEVELOPMENT_PLAN.md` covers sheet scanning, but its phase list doesn't mention board groups,
caller's-board photos or saving photos to the Photos app. `README.md` covers all of them.

## 10. Open questions for Alex

- Do cruise rules ever require placements that don't overlap for "at least N"? Today overlapping ones count.
- Should a confident photo of the caller's board apply without the review step?
- The GitHub repo is public, but the to-do doc suggests a private one. Is public intended?

## 11. Session log

Newest first. Add a line when you finish a piece of work.

- **2026-12-29**: Scans also read the number in the FREE square (branch `free-space-number`, not merged;
  waiting for Alex to try it on the phone). Can be switched off on the Cards screen.
- **2026-12-29**: Fixed false positives when reading the caller's board with few or no numbers called
  (merged into `main`). A photo of the board now also adds the newest ball, and
  the app says so when it could only read one number. 13 of 14 new stage photos read exactly; the other is blurred.
- **2026-12-29**: Cards and groups can be archived, which hides them from Cards, groups and New game
  until they're restored. Tested by Alex and merged into `main`.
- **2026-12-28**: Squares that can't be part of any win are blank during play, and a number that only
  lands on one is a miss. Columns the rule never uses can't be called (`BingoGame.callableColumns`);
  a photo of the caller's full board still applies as read. Merged into `main`.
- **2026-12-25**: Separate buzzes for a hit, one away and bingo, a clear Hit/Miss line after each
  call, and a "Keep open" switch on the keypad. The buzzes can only be
  felt on a real iPhone.
- **2026-12-25**: UI overhaul ("C home + B play" design): new Home, Play, New game, Cards and Patterns
  screens, pause/resume, BINGO takeover, pattern favorites and editing, persistent review status,
  numpad, choose call photos from Photos, tap-to-call, Undo/Redo. Design rules written up in
  `UI_DESIGN.md`. Merged into `main` with the past-games work and pushed.
- **2026-12-25**: Finished games are now kept, and can be named and given notes (branch `past-games`).
- **2026-12-24**: Added the cruise pattern library (24 built-in patterns), saved patterns with a
  "Saved and cruise patterns" picker on the Winning rule screen, and a fix so a picked pattern
  loads and its name and picture show at the top. Tested by Alex, merged into `main` (not pushed).
- **2026-12-20**: Light and dark mode colors (`StatusColors`), and a white camera icon on scan buttons.

- **2026-12-19**: Expanded this file so a new agent can start cold, and checked it against the repo.
- **2026-12-19**: Added "Scan sheet of 6" with the "Check the cards" and Fix screens. Tested by Alex on
  the phone, merged and pushed (`36f93fd`, `66fdb23`, `fa19c69`).
- **2026-12-19**: Camera photos are also saved to the Photos app (`a10bd22`).
- **2026-12-19**: Created this handoff file.
