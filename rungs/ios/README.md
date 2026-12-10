# Rungs for iPhone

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
| `tools/gen-puzzles.mjs` | Makes `rungs-puzzles.json` and the parity fixture by running the website's own code. |
| `icon/icon.html` | Source of the app icon (render at 1024 x 1024). |
| `icon/achievement.html`, `GameCenter/` | Source and renders of the Game Center achievement pictures (1024, no transparency). |

## The website is the source of truth

The puzzles, the schedule and the shuffles live in `rungs/index.html`. When the website changes them, run:

```
node rungs/ios/tools/gen-puzzles.mjs          # rewrite the puzzle book and fixture
node rungs/ios/tools/gen-puzzles.mjs --check  # fail if the app has drifted from the website
```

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

Debug builds accept test switches (release builds ignore them): `-RungsDay 2026-11-20`, `-RungsReset`,
`-RungsNoGameCenter`, `-RungsSkipTutorial`. Set `TEST_RUNNER_RUNGS_SNAP_DIR=/some/dir` to save screenshots from the
tap test.
