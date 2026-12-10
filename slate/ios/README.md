# Slate for iPhone

A SwiftUI rebuild of [Slate](https://gameshelf.co/slate), made for the phone. Same daily puzzle as the website, every day.

## What's here

| Folder | What it is |
|---|---|
| `App/App/Engine` | The game: the daily puzzle, rules, difficulty stars, stats. No UI. |
| `App/App/Services` | Haptics, Game Center, daily reminder, the Game Shelf results file, saved state. |
| `App/App/Views` | The screens. |
| `App/AppTests` | Rules tests, and the parity test: every day from launch to 2029 must match the website. |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `tools/gen-words.mjs` | Makes `slate-words.json` and the parity fixture from the website's own code. |
| `icon/icon.html` | Source of the app icon (render at 1024 x 1024). |

## The website is the source of truth

The word lists and the daily-puzzle formula live in `slate/index.html`. When the website changes them, run:

```
node slate/ios/tools/gen-words.mjs          # rewrite the word list and fixture
node slate/ios/tools/gen-words.mjs --check  # fail if the app has drifted from the website
```

## Game Shelf results

Each finished daily game is written to the App Group `group.com.runmast.gameshelf`, file
`GameShelf/results/slate.json`, in the same shape the website sends to Game Shelf (plus `"source": "ios-app"`).
The Game Shelf iPhone app reads it with no taps.

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=slate-test" CODE_SIGNING_ALLOWED=NO
```

Debug builds accept test switches (release builds ignore them): `-SlateDay 2026-03-01`, `-SlateReset`,
`-SlateNoGameCenter`, `-SlateSkipTutorial`. Set `TEST_RUNNER_SLATE_SNAP_DIR=/some/dir` to save screenshots from the tap test.
