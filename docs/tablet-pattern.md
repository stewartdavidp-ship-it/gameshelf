# Tablets: the pattern from Slate (2026-12-12)

Status: **agreed as the pattern for the other five apps** (David, 2026-12-13: "Yes, copy it").
Corrected 2026-12-31 with what the other apps found: connecting a keyboard on Android (step 1), the first Return after a
touch on Android (step 5), the iPad's window buttons (step 9), and how to test all three.

Slate is the pilot for making every Game Shelf app a real tablet app on iPad and Android tablets (David, 2026-12-12),
following ServiceHouse's tablet standard (`docs/services/tablets.md` in servicehouse, section 3). This note is what the
other five sessions (Rungs, Quotle, Parity, Word Boxing, the Game Shelf hub) copy.

Before and after, dark (from the tap tests): [iPad upright](tablet-pattern/ipad-portrait.jpg) ·
[iPad sideways](tablet-pattern/ipad-landscape.jpg) · [iPad split screen at half width](tablet-pattern/ipad-split-half.jpg) ·
[Android tablet sideways](tablet-pattern/android-tablet-landscape.jpg) ·
[Android tablet upright](tablet-pattern/android-tablet-portrait.jpg).

## The rule: one layout, chosen by the space the screen has

Never "is this an iPad?". Always "how wide is the space I'm drawn in?", so split screen, Stage Manager, iPadOS 26
windows, foldables and Android split screen all get the right layout without asking.

| Width the game has | Layout |
| --- | --- |
| Under 600 pt (iOS) / 600 dp (Android) / 768 px (web) | The phone layout, unchanged. Also what a tablet in split screen at half width gets |
| 600 and up, taller than wide | One column, centered, at most 720 across; board and keyboard grow to a top size |
| 600 and up, wider than tall | Board on the left, scores and keyboard on the right, header across the top |

The sizes (Slate's; scale to your own board):

| | Phone | Tablet top size |
| --- | --- | --- |
| Board tile | 58 | 84 |
| Keyboard key | 52 | 72 (gap 8) |
| Column | full width | 720 |
| Text | 1× | 1.15× |
| Results card (Android) | bottom sheet | 520 wide dialog, centered |
| Tutorial and pages | full width | 560 / 640 reading width, centered |

Tiles are always the smaller of "fits the width" and "fits the height", then clamped between 34 and the top size, so a
short wide window shrinks the board instead of scrolling. Slate's board is 7.6 tiles wide (5 squares, gaps, the score
column and the matching space on the left) and 8.91 tiles tall.

The numbers live in one small type per platform, with unit tests:

- iOS: `slate/ios/App/App/Views/GameLayout.swift` (`GameLayout(width:height:)`, read inside a `GeometryReader`)
- Android: `slate/android/app/src/main/java/com/runmast/slate/ui/GameLayout.kt` (`GameLayout(maxWidth, maxHeight)`
  inside `BoxWithConstraints`) and `LocalWide`, a CompositionLocal set at the root from the app's real width
- Web: two media queries in `slate/index.html`: `(min-width: 768px)` and `(min-width: 1024px) and (orientation: landscape)`

## What to copy

1. **The platform switches.**
   - iOS: `TARGETED_DEVICE_FAMILY = "1,2"` in every build configuration of every target, and
     `UISupportedInterfaceOrientations~ipad` with all four directions in Info.plist. The iPhone keeps
     `UISupportedInterfaceOrientations` = portrait. No `UIRequiresFullScreen`.
   - ServiceHouse's release build rewrites both from the app's record, so the record must say `"tablet"` too (see
     "Before the store" below), or a release build turns it back into an iPhone-only app.
   - Android: remove `android:screenOrientation` from the manifest; keep `android:appCategory="game"`; set the
     orientation at runtime in `MainActivity` from `resources.configuration.smallestScreenWidthDp` (portrait under 600,
     `SCREEN_ORIENTATION_UNSPECIFIED` from 600), in `onCreate` before `super.onCreate` and again in
     `onConfigurationChanged` (a foldable opening or closing). `configChanges` lists what must not recreate the activity,
     so the game in progress stays:
     `orientation|screenSize|screenLayout|smallestScreenSize|keyboard|keyboardHidden|navigation|uiMode|density`.
     `keyboard` and `navigation` are the easy ones to miss: without them, connecting or removing a keyboard mid-game
     restarts the screen. (An earlier version of this note said to leave the list as it was; Slate's didn't have them.)
2. **The layout type** (`GameLayout`) and the screen built from it: an `if sideBySide { HStack } else { VStack }` at
   the top of the game screen, both branches built from the same pieces (header, scores, board, footer/keyboard). The
   game's state lives in the model, so swapping branches on a turn keeps the guess and the picked square.
3. **Sheets as cards.** iOS: a plain `.sheet` already shows as a centered form sheet on an iPad (detents are ignored at
   regular width; seen in Slate's iPad screenshots), so nothing to do. Android: when `LocalWide.current`, show the sheet's content in a `Dialog` with
   `usePlatformDefaultWidth = false` and a 520 dp card, instead of `ModalBottomSheet`. `AlertDialog`s are fine as they are.
4. **Reading width** for tutorial cards and full-screen pages (560 / 640), centered.
5. **A hardware keyboard.** Both platforms catch keys at the bottom of the app, not with the UI framework's focus:
   - iOS: `KeyCatcher` (`slate/ios/App/App/Views/KeyCatcher.swift`), a small `UIViewRepresentable` whose `UIView` takes
     first responder and reads `pressesBegan` (`UIKey.keyCode` for Return, Delete and the arrows, the key's characters for
     letters), put behind the game screen with `.background(KeyCatcher(active: !sheetShown) { ... })`. It resigns while a
     sheet is up, so the sheet's own `.keyboardShortcut(.cancelAction)` (Escape) works, and takes first responder back when
     the sheet closes. Command, Control and Option presses always pass on, so `⌘,` on the menu button still works.
     **Don't use SwiftUI's `.focusable()` + `.onKeyPress`:** Slate tried it first, and on the iPad simulator the game screen
     never got focus, so `XCUIApplication.typeKey` reached nothing (the tap test caught it).
   - Android: override `Activity.dispatchKeyEvent` (not a Compose key modifier: Compose's own focus would otherwise eat
     the arrow keys) and handle only while the board is in front (`keysLive`, set from the root composable in a
     `SideEffect`).
   - **Android loses the first Return after a touch** unless something on the screen already has the focus. A touch puts
     the window in "touch mode", where buttons can't hold the focus; the next Return or arrow is then used up choosing
     something to focus, and `dispatchKeyEvent` never hears it. Letters aren't affected. Two fixes, both in use:
     - Parity and Slate: `holdKeyFocus()` in `MainActivity`. The window's content frame is `isFocusableInTouchMode`,
       draws no highlight, is hidden from screen readers, and asks for the focus at the end of `onCreate`.
       `dispatchTouchEvent` asks again on every `ACTION_DOWN`, because Tab moves the focus to a button and the next touch
       would otherwise leave nothing holding it.
     - Word Boxing and the hub: `HoldsFocus` (Word Boxing's `ui/HardwareKeys.kt`), a Compose `focusTarget` around the
       screen that asks for the focus whenever nothing inside it has it. Use this one when the screen has text boxes.
   - The model gets small functions (`keyLetter`, `keyErase`, `keyReturn`, `keyMove`) beside the tap functions, so both
     platforms behave the same. Slate's keys: a letter fills the gold square (picking the first open one if none is),
     Shift and a letter is a clue, Delete takes the last letter back out, Return goes to the next word (Slate checks a word
     when it's full, so there's nothing to submit), arrows move the gold square. Games with a real "submit" make Return
     submit.
6. **The tap tests.** Same test file, runs everywhere; tablet-only tests skip themselves on phones.
   - iOS: `isTablet` from `TAP_TABLET` (`ios.py tap-test APP --tablet` sets it) or the idiom.
     `testTabletTurnsMidGame` (portrait, a guess, turn with `XCUIDevice.shared.orientation = .landscapeLeft`, check the
     guess and picked square survived, play to the end sideways, results sideways, turn back),
     `testTabletNarrowWindow` (the half-width window) and `testHardwareKeyboardTypes` (`app.typeKey`). On iOS the
     keyboard test is iPad-only and types one letter, because that is all XCUITest delivers: on the iPhone simulator
     `typeKey` reaches nothing (a debug probe showed the key catcher holding first responder in the key window and
     hearing nothing), and on the iPad simulator letters arrive but `typeKey`'s Delete and Return never do. Delete,
     Return and the arrows get unit tests on the model instead (`AppTests/KeyboardTests.swift`). Android's
     `sendKeyDownUpSync` delivers every key, so its test checks them all.
   - Android: `isTablet` from the instrumentation argument `tablet=1` (`android.py tap-test APP --tablet`), the same
     three tests, turning with `UiAutomation.setRotation` and checking which way the window ended up (the Pixel Tablet's
     natural direction is landscape), keys with `Instrumentation.sendKeyDownUpSync`.
   - A keyboard connecting, and the first Return after a touch (Android; `keyboardPluggedInKeepsTheGame` and
     `returnWorksRightAfterATouch` in Slate's `TapTest.kt`): make a keyboard with the `uinput -` shell command through
     `UiAutomation.executeShellCommandRw`. Give it letters but **not** an OK key (`KEY_OK`), or Android takes it for a
     remote control and `Configuration.keyboard` never changes. Touch with `Instrumentation.sendPointerSync`: Compose's
     `performClick` never puts the window in touch mode, so a test that uses it passes with the bug there. Check
     `isInTouchMode` before pressing Return, and try both "a touch" and "a touch, Tab, a touch".
   - Screenshots: save them where the tools collect them. iOS: `TAP_SNAP_DIR`, and take
     `XCUIScreen.main.screenshot()` turned upright yourself (`app.screenshot()` comes back sideways and cropped when the
     device is turned). Make the image from `pngRepresentation` and decide by the CGImage's pixel size, not `UIImage.size`:
     the picture is 2048 × 2732 with the game on its side, and checking `UIImage.size` never triggered the turn
     (`upright()` in Slate's `TapTest.swift`). Android: `uiAutomation.takeScreenshot()` into `targetContext.getExternalFilesDir("snaps")`.
7. **The website:** the two media queries. Keep the board's `max-width` tied to the viewport height so the board and
   keyboard fit without scrolling sideways on a 13-inch iPad.
8. **The features row** `tablet-layouts` (service tag `tablets`), `has` on web, iOS and Android, in the same PR. Run
   ServiceHouse's `features.py install` first if `.github/servicehouse/vocabulary.json` doesn't know `tablets` yet.
9. **The iPad's window buttons.** From iPadOS 26, a window that isn't full screen has close, minimize and full-screen
   buttons drawn over its top left corner, about 62 points across and 65 down, on top of anything the app has there. The
   safe area doesn't allow for them. Two ways to move out of the way, both iOS 26 and later and iPad only, and both
   doing nothing in full screen or on an iPhone:
   - The top row doesn't scroll (Parity, Slate, Word Boxing): `.clearOfWindowControls()` on that row, which is
     `.containerCornerOffset(.leading, sizeToFit: true)`. Put it inside the row's own side padding.
   - The top row is inside a `ScrollView` or `List` (the hub, Quotle): that call does nothing there. Read
     `geo.containerCornerInsets.topLeading` in a `GeometryReader` outside the scrolling view and pass the shift in
     (`headerShift` in Quotle's `GameLayout.swift`; `windowButtons` in the hub's `HubScreen.swift`).
   Look at every screen with something top left, not only the game.
   Before and after, dark: [Slate](tablet-pattern/window-buttons-slate.jpg) ·
   [Quotle](tablet-pattern/window-buttons-quotle.jpg) · [Word Boxing](tablet-pattern/window-buttons-word-boxing.jpg).
   A narrow window can also be much taller than any iPhone, so check that the board still fits its width (Slate's didn't).

## Split screen and resized windows in the tests

**A resized iPad window can be tested for real.** `testTabletResizedWindow` (in the apps' `TapTest.swift`) drags the
window's bottom right corner through SpringBoard's coordinates, checks that nothing the app draws is under the window
buttons at three sizes (side by side, one wide column, phone width), then drags it back and checks that full screen is as
it was. Three things to know: the window shrinks around the middle of the screen, so aim by its new frame, and iPadOS remembers
the size between launches, so put it back in `tearDown` (a tap that finds nothing ends the test before its last lines).
Put the on-screen keyboard away first: it covers the corner.

Neither the iPad simulator nor the Pixel Tablet emulator can be put into split screen from a test. Slate adds a
debug-only launch switch that draws the app in a column of a given width, the width split screen gives at half a 13-inch
iPad (507 points): iOS `-SlateNarrow 507` (`DebugNarrow` in `SlateApp.swift`), Android extra `slateNarrow=507`. Release
builds ignore both. It checks the layout choice, not iPadOS's own window handling, so look at real split screen by hand
once before a store release.

## What was Slate-specific

- The board's proportions (7.6 × 8.91 tiles) and the 470 / 96 point allowances for header, scores and keyboard. Measure
  your own screen's pieces.
- A pre-existing bug the tall iPad screen showed: each row's empty score slot (`Color.clear`) stretched to fill the
  height, spreading the rows apart. Look for flexible views (`Color.clear`, `Spacer`, `maxHeight: .infinity`) inside a
  board's rows; phones were too short to show it.
- Return meaning "next word" (no submit in Slate).
- The website's chalkboard layout is its own design; its media queries only resize and rearrange it.

## Before the store

- The app's ServiceHouse record needs `"tablet": {"why": "..."}` (or `"tablet": true` in the ios block) before the next
  release build, or `ios.py build` writes `TARGETED_DEVICE_FAMILY = 1` back. With it, `ios.py store` then needs the
  13-inch iPad screenshots (2064 × 2752) beside the iPhone ones.
- Once an app says it supports iPad, Apple reviews it on an iPad: a layout bug there blocks the whole update. Run
  `ios.py tap-test APP --tablet` and `android.py tap-test APP --tablet` before each release.
