# Word Boxing for iPhone

A SwiftUI rebuild of [Word Boxing](https://gameshelf.co/wordboxing), made for the phone: spar the computer, Pass & Play on
one phone, or box online against iPhone and website players in the same lobby, with the same rating.

## What's here

| Folder | What it is |
|---|---|
| `App/App/Engine` | The game: words and points, the website's rules (who swings first, free reveals, the Advanced plan check, Elo and ranks), a match (`Duel`), and the computer opponent. No UI. |
| `App/App/Online` | Online play over Firebase REST (no SDK): guest sign-in, the `games/CODE` protocol the website uses, the lobby, the rating and leaderboard. |
| `App/App/Services` | Haptics, synthesized sounds, Game Center, the Game Shelf results file, stats and settings. |
| `App/App/Views` | The screens: home, setup, pick or plan your word, the fight (tap to jab, hold to throw the knockout), round and match results, online, menu. |
| `App/AppTests` | Rules tests; the parity test (scores, first turn, plan messages, reveals and Elo must match the website); an online test (skipped unless `WB_ONLINE=1`). |
| `App/AppUITests` | The tap test: taps every control and fails if one changes nothing. |
| `tools/gen-fixture.mjs` | Makes the word file and the parity fixture by running the website's own code from `wordboxing/index.html`. |
| `icon/` | Sources of the app icon and the Game Center pictures (render at 1024 x 1024 with headless Chrome). |
| `GameCenter/` | Achievement pictures, uploaded by `ios.py standup`. |

## The website is the source of truth

The word list, letter points and rules live in `wordboxing/index.html`. When the website changes them, run:

```
node wordboxing/ios/tools/gen-fixture.mjs          # rewrite the word file and the fixture
node wordboxing/ios/tools/gen-fixture.mjs --check  # fail if the app has drifted from the website
```

The parity test has teeth: changing the tie rule for who swings first, or one plan message, fails it.

## Online

The app talks to the website's Firebase project (`word-boxing`) over REST and server-sent events, with the website's
public browser key. It writes the same `games/CODE`, `lobby`, `users/UID` and `leaderboard/UID` records the website does,
so an iPhone and a browser can box each other. Proven both ways on 2026-12-09: the website hosting and the iPhone
joining, and the other way round, each a full match with ratings moving on both sides.

Differences from the website, on purpose or forced:

- REST has no `onDisconnect`. The app writes `connected` and `lastSeen` when it goes to the background or comes back,
  and every 30 seconds while a match is on. If the other boxer is away for 60 seconds the app claims the win, as the
  website does.
- In a rematch, the red corner also clears `forfeitedBy` and `disconnectWinner` (the website leaves them).
- "Delete my online profile" (menu) removes the rating, the leaderboard row and the guest sign-in.

## Game Shelf results

Each finished match against the computer or online is written to the App Group `group.com.runmast.gameshelf`, file
`GameShelf/results/wordboxing.json`, in the same shape the website sends to Game Shelf (plus `"source": "ios-app"`).
Pass & Play is saved too but never touches the streak.

## Game Center

Leaderboards (`wordboxing.rating`, `.match_wins`, `.best_streak`) and eight achievements; it never gates play. Following
servicehouse ios-apps.md section 11, the app does not sign in at launch: it signs in after the first finished match of a
session (that match's result is sent once sign-in completes) or when the player opens the leaderboards. After the first
sign-in it shows a card once per phone, "On leaderboards you'll appear as …", with Change name (Apple's profile screen)
and Keep it. The answer is kept in the shared App Group under `gamecenter.nameAsked`, so no other Game Shelf game asks
again.

## Building and testing

Builds and signing run only on the build Mac through servicehouse's `tools/ios.py`. To test on a simulator there:

```
xcodebuild test -project App/App.xcodeproj -scheme App \
  -destination "platform=iOS Simulator,name=wordboxing-test" CODE_SIGNING_ALLOWED=NO
```

Debug builds accept test switches (release builds ignore them): `-WordBoxingReset`, `-WordBoxingNoGameCenter`,
`-WordBoxingSilent` (build Macs stay silent), `-WordBoxingFast` (the computer answers at once), `-WordBoxingSeed 42`.
Set `TEST_RUNNER_WB_SNAP_DIR=/some/dir` to save screenshots from the tap test.

The online test uses throwaway guests named "WB Test …" and deletes them, their games and leaderboard rows afterwards:

```
TEST_RUNNER_WB_ONLINE=1 xcodebuild test ... -only-testing:AppTests/OnlineMatchTests/testTwoGuestsFinishAMatchAndARematch
```

`testBoxTheWebsite` plays a browser: `TEST_RUNNER_WB_WEB=host` (the app hosts and prints `WBCODE=`) or
`TEST_RUNNER_WB_WEB=join TEST_RUNNER_WB_CODE=ABCDE`. It picks CRANE, then PLUMB, jabs once, then throws the knockout.
