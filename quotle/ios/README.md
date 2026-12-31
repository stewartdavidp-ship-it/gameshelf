# Quotle for iPhone and iPad

The daily Quotle game (gameshelf.co/quotle) as a native SwiftUI app: the same quote as the website every day, the same
rules, and the story behind each quote from quotle.info, read natively. Bundle ID `com.runmast.quotle`, store name
"Quotle by GameShelf".

| Path | What it is |
| --- | --- |
| `App/App/Engine` | The game with no screen: the quote list and daily order (`Library`), the rules (`Game`), stats and quills, quotle.info records (`Story`). |
| `App/App/Services` | Saving, Game Center, Game Shelf hand-off (App Group), reminders, haptics, reading aloud, fetching the feed and stories (`QuoteSource`). |
| `App/App/Views` | The screens: the quote, What You Know, the list of people by era, Popular mix-up!, the after-game story, menu. |
| `App/App/quotle-data.json` | The website's 310 built-in quotes, a copy of quotle.info's feed, and the built-in author histories. |
| `App/AppTests` | Rules tests, and the parity test: every day from launch to mid-2032, in two time zones, with and without the feed, must match the website. |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `tools/gen-quotes.mjs` | Makes `quotle-data.json` and the parity fixture from the website's own code. |
| `icon/icon.html`, `icon/achievement.html` | Sources of the app icon and achievement pictures (render at 1024 x 1024, no transparency). |
| `GameCenter/` | Achievement pictures, one per vendor id, read by servicehouse `ios.py standup`. |

## iPhone and iPad

One layout, chosen by the width it has (`App/App/Views/GameLayout.swift`, `docs/tablet-pattern.md`): under 600 points the
phone's; from 600 a centered column; from 600 and wider than tall, the quote and clues on the left with the list of people
always open on the right. What's typed and who's picked live in `GameModel`, so a turn keeps them. The search box is the
system's own; Return picks the first match and then guesses, and the arrows move the pick. The Android app has the same
numbers in its `GameLayout.kt`.

## Where the quotes come from

The order of days is the website's, not the app's. Before 2026-10-12 it is file order from launch (which depends on the
phone's time zone, as on the website). From 2026-10-15 it is quotle.info's published feed
(`https://quotle.info/data/game/feed.json`), which locks past days and the next 60. Other days use the website's spread
order. The app carries a copy of the feed and fetches a fresh one when it opens, so new quotes arrive without an app
update. The corpus is not forked: rerun the generator to refresh the bundled copy.

```
node tools/gen-quotes.mjs                 # rebuild data and fixture, keep the bundled feed copy
node tools/gen-quotes.mjs --refresh-feed  # also take today's feed from quotle.info
node tools/gen-quotes.mjs --check         # fail if the committed files are out of date
```

After the game, the story comes from the quote's quotle.info record (`/data/quotes/<slug>.json`), cached on the
phone. The next 7 days are fetched ahead. With no network the app shows the website's built-in author history instead.

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=quotle-test" CODE_SIGNING_ALLOWED=NO
```

Debug builds accept test switches (release builds ignore them): `-QuotleDay 2026-03-01`, `-QuotleReset`,
`-QuotleNoGameCenter`, `-QuotleSkipTutorial`, `-QuotleOffline`, `-QuotleNarrow 507` (a column that wide, as split screen on an iPad makes it), `-QuotleSilent` (never read aloud; the tap test uses it so the build Mac stays quiet), and the `QUOTLE_STORY_FIXTURE` environment variable
(a quotle.info record as JSON). `ios.py tap-test quotle --tablet` runs the tap test on an iPad. Set `TEST_RUNNER_QUOTLE_SNAP_DIR=/some/dir` to save screenshots from the tap test.
