# Parity for iPhone and iPad

A SwiftUI rebuild of [Parity](https://gameshelf.co/parity), made for the phone, with its own iPad layout ([the tablet pattern](../../docs/tablet-pattern.md); sizes in `App/App/Views/GameLayout.swift`). Same daily boards as the website, every day.

## What's here

| Folder | What it is |
|---|---|
| `App/App/Engine` | The game: rules, the move tables (every board's distance from home), the daily board, stats. No UI. |
| `App/App/Services` | Haptics, Game Center, daily reminder, the Game Shelf results file, saved state. |
| `App/App/Views` | The screens: board (drag or tap-tap), your path (undo and redo), result, menu. |
| `App/AppTests` | Rules tests, and the parity test: every daily board, par and hint from launch to 2029 must match the website. |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `tools/gen-fixture.mjs` | Makes the parity fixture by running the website's own code from `parity/index.html`. |
| `icon/` | Sources of the app icon and the Game Center pictures (render at 1024 x 1024). |
| `GameCenter/` | Achievement pictures, uploaded by `ios.py standup`. |

## The website is the source of truth

The rules and the daily-board formula live in `parity/index.html`. When the website changes them, run:

```
node parity/ios/tools/gen-fixture.mjs          # rewrite the fixture
node parity/ios/tools/gen-fixture.mjs --check  # fail if the app has drifted from the website
```

The parity test fails on a one-line change in the search order (2,078 differences), so it has teeth.

One difference on purpose: the website's streak never resets; the app counts days in a row.

## Game Shelf results

Each solved daily board is written to the App Group `group.com.runmast.gameshelf`, file
`GameShelf/results/parity.json`, in the same shape the website sends to Game Shelf (plus `"source": "ios-app"`).

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=parity-test" CODE_SIGNING_ALLOWED=NO
```

The app target is optimized in Debug too: unoptimized, building the move tables took 6 s on the simulator; optimized, 0.15 s.

Debug builds accept test switches (release builds ignore them): `-ParityDay 2026-09-28`, `-ParityReset`,
`-ParityNoGameCenter`, `-ParitySkipLessons`, `-ParityNarrow 507` (draws the game that many points wide, as iPad split screen
does), `-ParityKeyProbe` (says which keys arrived). The tap test saves screenshots to `TEST_RUNNER_TAP_SNAP_DIR` (ServiceHouse
sets it) or `TEST_RUNNER_PARITY_SNAP_DIR`.
