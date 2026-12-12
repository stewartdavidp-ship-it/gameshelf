# Game Shelf for iPhone

The hub app: one place for your daily puzzle results, streaks and history. A SwiftUI app with a home-screen widget,
built from the web hub at [gameshelf.co/app](https://gameshelf.co/app).

Its main feature: results from Slate, Parity, Rungs and Quotle arrive with no taps. Each game's iPhone app writes
`GameShelf/results/<game>.json` into the App Group `group.com.runmast.gameshelf`, and this app and its widget read them.
For other games you copy the share text and tap Paste. The website's own parsers read it, so a result means the same here
as on gameshelf.co.

## What's here

| Folder | What it is |
|---|---|
| `App/Shared` | Read by both the app and the widget: the results reader, days, streaks, the shelf, settings. |
| `App/App/Services` | The catalog, the paste parser (JavaScriptCore), haptics, reminders, Game Center. |
| `App/App/Views` | The screens: Today, History, Discover, More. |
| `App/App/Resources` | `parsers.js` and `catalog.json`, generated from the website. Don't edit them. |
| `App/Widget` | The home-screen and lock-screen widget. |
| `App/AppTests` | The results-reader test (each game's real file format, in `Fixtures/`), streaks, the parsers, the catalog. |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `tools/gen-data.mjs` | Makes `parsers.js` and `catalog.json` from the website. |
| `icon/icon.html` | Source of the app icon (render at 1024 x 1024). |

## The website is the source of truth

The paste parsers live in `app/index.html` (the `PARSERS` list) and the game list in `app/catalog.json`. When either
changes, run:

```
node app/ios/tools/gen-data.mjs          # rewrite parsers.js and catalog.json
node app/ios/tools/gen-data.mjs --check  # fail if the app has drifted from the website
```

The app also fetches the live `https://gameshelf.co/app/catalog.json` and keeps it, so new games show up in Discover
without an app update. The bundled copy is for the first launch and for no network.

## Results files

The reader is lenient because the four games' files differ:

- Slate, Rungs and Quotle write `streak` as `{current, max}`; Parity writes a plain number.
- Parity writes two results a day, Easy and Hard (`meta.mode`); both are kept.
- Rungs' `puzzleId` is the UTC date. The day is always the `date` field, each game's local day.
- A broken or unknown file is skipped; the others still read.

`Fixtures/` holds one file per game in its exact format. `testFixturesMatchTheGamesWriters` reads each game's
`ShelfStore.swift` in this repository and fails if a game starts writing a field the fixture lacks. Rungs' app is on its
own branch until it merges, so its fixture was checked by hand against that branch.

## Debug switches

Debug builds only; release builds ignore them.

| Launch argument | Does |
|---|---|
| `-GSReset` | Start fresh: no pasted results, the default shelf, nothing asked yet. |
| `-GSFixtures` | Simulator only: write made-up results for the last 24 days in each game's format. |
| `-GSDay 2026-12-09` | Pretend today is that day. |
| `-GSNoGameCenter` | Don't sign in to Game Center. |
| `-GSNoOpen` | Play buttons show what they'd open instead of leaving the app. |
| `-GSOffline` | Don't fetch the live catalog. |
| `-GSNameCard Name` | Show the one-time Game Center name card with a made-up name. |

Game Center never signs in at launch. It signs in when a new result arrives or on a tap of Game Center in More, then
shows the one-time name card that every Game Shelf app shares (`gamecenter.nameAsked` in the App Group).

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=gameshelf-test" CODE_SIGN_IDENTITY=-
```

On the iPhone Duo simulator, tabs show as a sidebar and sheets as popovers; the tap test handles both.
