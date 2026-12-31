# Rungs for iPhone and iPad

A SwiftUI rebuild of [Rungs](https://gameshelf.co/rungs), made for the phone. Same daily puzzle as the website, every
day: pair eight words into four phrases, stack them on the ladder from least to most, and find the hidden ladder.

## What's here

| Folder | What it is |
|---|---|
| `App/App/Engine` | The game: the puzzle book and schedule, the rules, stats. No UI. |
| `App/App/Services` | Haptics, Game Center, daily reminder, the Game Shelf results file, saved state. |
| `App/App/Views` | The screens: the ladder and word pool, the ladder question, results, past climbs, menu. |
| `App/AppTests` | Rules tests, and the parity test: every day to the end of 2029, in five time zones, must match the website. |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `icon/icon.html` | Source of the app icon (render at 1024 x 1024). |
| `icon/achievement.html`, `GameCenter/` | Source and renders of the Game Center achievement pictures (1024, no transparency). |

## The puzzles come from the website

The puzzles and the schedule live in one file, `rungs/puzzles.json`, served at gameshelf.co/rungs/puzzles.json. The
website reads it, and the app downloads it when it opens or comes back to the front (`Services/PuzzleUpdates.swift`),
keeps the last good copy for when it's offline, and has a copy built in (`App/App/rungs-puzzles.json`) for its first
launch. So adding puzzles is a website publish, not an App Store update. The file's "about" says how to add them.

When `rungs/puzzles.json` or the website's schedule code changes, run:

```
node rungs/tools/gen-puzzles.mjs          # remake the built-in copy and the parity fixture
node rungs/tools/gen-puzzles.mjs --check  # fail if the app has drifted from the website
```

The schedule is a list of parts, each starting on a Rungs number, so adding puzzles never changes a day already
played; gen-puzzles refuses to write anything that would.

The website counts days from a UTC midnight launch date in local time, so in places with daylight saving it repeats a
puzzle number the day after the clocks spring forward and skips one after they fall back, and US numbers run one
ahead of Europe and Asia in winter. The app copies this on purpose, so a phone and a browser in the same place always
show the same puzzle. The parity test covers New York, Los Angeles, London, Sydney and Tokyo.

## Game Shelf results

Each finished daily game is written to the App Group `group.com.runmast.gameshelf`, file
`GameShelf/results/rungs.json`, in the same shape the website sends to Game Shelf (plus `"source": "ios-app"`).
The Game Shelf iPhone app reads it with no taps. Practice games and the tutorial are never written.

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=rungs-test" CODE_SIGNING_ALLOWED=NO
```

Debug builds accept test switches (release builds ignore them): `-RungsDay 2026-11-20` (also keeps the built-in
puzzles), `-RungsOffline`, `-RungsPuzzlesURL http://...` (download a test copy of the puzzle file), `-RungsReset`,
`-RungsNoGameCenter`, `-RungsSkipTutorial`. Set `TEST_RUNNER_RUNGS_SNAP_DIR=/some/dir` to save screenshots from the
tap test.
