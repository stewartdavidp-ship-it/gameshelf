# Slate on the App Store: listing

Entered 2026-12-10 through the App Store Connect API (team key, on mini2), except App Privacy, which only the website has.

**Name:** Slate by GameShelf
**Subtitle** (30 max): Eight five-letter words a day
**Promotional text** (170 max): A new puzzle every day: eight five-letter words with the vowels filled in. Guessing is free, clues cost a point, and the lowest score wins.
**Keywords** (100 max): word game,daily puzzle,five letter,vowels,brain teaser,crossword,word search,streak,logic,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/slate/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Games, with Word and Puzzle  ·  **Price:** Free, all 175 countries and regions, new ones included
**Age rating:** every question answered None / No
**Content rights:** no third-party content
**Build:** 6 (1.0)  ·  **Game Center:** 3 leaderboards and 8 achievements added to version 1.0
**App Review:** no sign-in needed; notes explain play, clues and optional Game Center

**Description:**

Slate is a daily word puzzle from Game Shelf.

Every day there are eight five-letter words, the same for everyone. The vowels are already in place. You find the rest.

How it works
• Tap a square, then a letter. Tap it again to erase. When a word is full, it's checked. A made-up word just clears, at no cost.
• Stuck? Hold a letter to see where it appears in every word.
• A wrong real word or a letter clue adds 1 point to every word you haven't solved yet, so solve early. Lower score wins.
• In Easy mode, solve a word and its letters fill in across the other words. Hard mode leaves you on your own.

Also in Slate
• A new puzzle every day, and earlier days to practice
• Stats, streaks, and daily leaderboards and achievements in Game Center
• An optional daily reminder, only if you haven't played yet
• Share your result without giving away the words
• Haptics you can feel as you play, and a dark design that's easy on the eyes
• No ads, no sign-up, nothing to buy

Slate is one of the daily games at Game Shelf (gameshelf.co).

## Screenshots (6.9-inch iPhone, 1320x2868)

Taken by `AppUITests/TapTest.testAppStoreShots` on an iPhone 17 Pro Max simulator (standard iOS runtime; the iPhone Duo's screen is
the wrong shape), dark appearance, status bar set to 9:41. It runs only when `SLATE_APPSTORE_SHOTS` is set:

```
TEST_RUNNER_SLATE_SNAP_DIR=<dir> TEST_RUNNER_SLATE_APPSTORE_SHOTS=1 xcodebuild test ... -only-testing:AppUITests/TapTest/testAppStoreShots
```

The debug-only `-SlateDemo <solve before> <clues> <solve after>` argument plays the game as a player would, so scores,
streaks and stats are real: a week of past days is played first, each with one clue spent late (scores 1 to 5).

1. `appstore-1-board.png`: a game under way
2. `appstore-2-clue.png`: holding a letter for a clue
3. `appstore-3-results.png`: a win (score 2, 8-day streak)
4. `appstore-4-stats.png`: statistics
5. `appstore-5-howto.png`: how to play
