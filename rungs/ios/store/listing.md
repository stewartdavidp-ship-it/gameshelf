# Rungs on the App Store: listing

Written 2026-12-10 for the Slate session, which enters it through the App Store Connect API (App Privacy on the website).
The same text is in `listing.json`.

**Name:** Rungs by GameShelf
**Subtitle** (30 max): Pair the words, climb a ladder
**Promotional text** (170 max): A new puzzle every day: eight words make four phrases. Pair them, stack them from least to most, and find the hidden ladder. Four tries.
**Keywords** (100 max): word game,daily puzzle,ladder,word pairs,phrases,brain teaser,word association,streak,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/rungs/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Games, with Word and Puzzle  ·  **Price:** Free
**Age rating:** every question answered None / No
**Content rights:** no third-party content
**Build:** 4 (1.0.0). Build 4 (1.0.0) from main 23c294b, uploaded 2026-12-10 12:31 UTC. It has the Game Center sign-in after results (PR 75) and the gameshelf-rungs://today link (PR 79). Apple was still processing it at 12:40 UTC; ios.py check rungs confirms when it reaches TestFlight.
**Game Center:** 3 leaderboards (rungs.daily, rungs.streak, rungs.climbs) and 8 achievements, to add to version 1.0

**Description:**

Rungs is a daily word puzzle from Game Shelf.

Every day there are eight words, the same for everyone. They make four two-word phrases. Pair them up, then stack the pairs on a ladder from least at the bottom to most at the top. You have four tries.

How it works
• Drag a word onto its partner, or tap two words. The pair lands on the lowest open rung.
• Drag a rung to move it, swipe it sideways to take it apart, or tap it to flip its words.
• Tap Climb to check. A cracked rung holds two words that belong with other partners. Once all four pairs hold, you see how many rungs are in the right place.
• One word in each phrase is a step on a hidden ladder. Once your pairs hold, you can name the ladder for free.
• Stuck? Hold the hint button to see how today's ladder hides.

Also in Rungs
• A new puzzle every day, and earlier days to practice
• A short tutorial with a practice ladder
• Stats, streaks, and daily leaderboards and achievements in Game Center
• An optional daily reminder, only if you haven't played yet
• Share your result without giving away the answer
• Haptics you can feel as you climb, and a dark design that's easy on the eyes
• No ads, no sign-up, nothing to buy

Rungs is one of the daily games at Game Shelf (gameshelf.co).

## App Privacy

Rungs collects nothing. Games, stats and settings stay on the phone. When a game ends, Rungs writes the result to a folder shared only with the Game Shelf app on the same phone (App Group), so nothing leaves the phone that way. If the player is signed in to Game Center, Rungs sends scores and achievements to Apple's Game Center, under the player's Game Center account; runMast never receives them. No ads, no analytics, no tracking, no accounts. App Privacy answer: Data Not Collected.

## Notes for App Review

No sign-in is needed, and nothing is for sale. On first launch, three short cards explain the game and offer a practice ladder (or Skip to go to today's puzzle).

How to play: the eight words make four two-word phrases. Drag a word onto its partner or tap two words to pair them. Stack the pairs from least (bottom) to most (top) and tap Climb. Four tries. A cracked rung means its two words belong with other partners. Once all pairs hold, a free question asks you to name the hidden ladder. Holding the lightbulb shows how today's ladder hides.

Game Center is optional. Rungs asks to sign in only after the first finished game or when you tap Leaderboards or Achievements, then once shows the name you'll appear under on leaderboards, with Change name and Keep it.

Earlier days can be played as practice from Menu, Past climbs; practice doesn't change stats. The gameshelf-rungs://today link, used by our Game Shelf app, opens today's puzzle.

## Screenshots (6.9-inch iPhone, 1320x2868)

Taken by `AppUITests/TapTest.testAppStoreShots` on an iPhone 17 Pro Max simulator (standard iOS 27.2 runtime), dark appearance,
status bar set to 9:41. It runs only when `RUNGS_APPSTORE_SHOTS` is set:

```
TEST_RUNNER_RUNGS_SNAP_DIR=<dir> TEST_RUNNER_RUNGS_APPSTORE_SHOTS=1 xcodebuild test ... -only-testing:AppUITests/TapTest/testAppStoreShots CODE_SIGNING_ALLOWED=NO
```

The debug-only `-RungsDemo <plan>` argument plays the game as a player would, one letter per step (b builds two rungs,
p climbs with two pairs crossed, o climbs with two rungs swapped, n names the ladder, w climbs the right ladder), so tries,
streak and stats are real: a week of past days is climbed first in 2, 3, 1, 2, 4, 2 and 2 tries.

1. `appstore-1-board.png`: today's puzzle under way, two rungs built and a word picked
2. `appstore-2-ladder.png`: all four pairs hold, and the hidden-ladder question opens
3. `appstore-3-results.png`: today's climb, won on the second try, 8-day streak
4. `appstore-4-stats.png`: statistics
5. `appstore-5-howto.png`: how to play
