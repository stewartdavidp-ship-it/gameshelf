# Parity on the App Store: listing

Written 2026-12-10 for the central App Store Connect entry (the Slate session fills it through the API; App Privacy on the website).
The same fields, machine-readable, are in `listing.json`.

**Name:** Parity by GameShelf
**Subtitle** (30 max): A daily nine-tile logic puzzle
**Promotional text** (170 max): A new board every day. Odd tiles move sideways, even tiles move up and down, and pairs that make 10 trade from anywhere. Get all nine home in par.
**Keywords** (100 max): number puzzle,logic,brain teaser,daily puzzle,tiles,math,swap,par,streak,mind game,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/parity/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Games, with Puzzle and Board  ·  **Price:** Free
**Age rating:** every question answered None / No
**Build:** 4 (1.0.0). It has Game Center sign-in after the first result (PR 76) and the gameshelf-parity://today link (PR 83).
**Game Center:** 3 leaderboards and 8 achievements

**Privacy:** Parity collects nothing. Games, stats and settings stay on the phone. The day's result is shared with the Game Shelf app on the same phone through an App Group, and never leaves the phone that way. If the player signs in to Game Center (optional), Apple receives their scores and achievements under their Game Center account; runMast receives nothing. The daily reminder is a notification scheduled on the phone. No analytics, ads, tracking or accounts. App Privacy answer: Data Not Collected.

**App Review notes:** No sign-in is needed. On first launch, short lessons teach the moves (a Skip button ends them). Then the game opens on a practice board; the bar under the board, "Play today's puzzle", opens today's board. Drag a tile onto a lit square to swap, or tap one tile and then another. Odd tiles move sideways, even tiles up and down, between neighbors that differ by 1; pairs that add to 10 swap from anywhere. The goal is 1 2 3 / 4 5 6 / 7 8 9. Hint shows a good move; holding Show me plays the answer. Game Center is optional: Apple's sign-in appears only after the first finished game or when Leaderboards is tapped. The daily reminder asks for notification permission only when turned on in the menu. Levels (Starter, Easy, Hard) are in the menu.

**Description:**

Parity is a daily number puzzle from Game Shelf.

Every day there's a new board of nine numbered tiles, the same for everyone. Put them back in order, 1 2 3 / 4 5 6 / 7 8 9, in as few moves as you can. Par is the fewest possible.

How it works
• Odd tiles move sideways and even tiles move up and down, swapping with a neighbor that differs by exactly 1.
• Partners that add up to 10 (1 and 9, 2 and 8, 3 and 7, 4 and 6) trade from anywhere on the board.
• On Easy, the 5 can jump to the center from anywhere. Hard takes that away.
• The big number shows how many moves you are from home after every move. Your path shows each step; drag back along it to undo.
• Stuck? Ask for a hint, or hold Show me to watch the answer.

Also in Parity
• Short lessons and practice boards to learn the moves, then Easy and Hard daily boards
• Free boards at any length you choose
• Stats, streaks, and daily leaderboards and achievements in Game Center
• An optional daily reminder, only if you haven't played yet
• Share your result without giving away the board
• Haptics you can feel as you play, and a dark design that's easy on the eyes
• No ads, no sign-up, nothing to buy

Parity is one of the daily games at Game Shelf (gameshelf.co).

## Screenshots (6.9-inch iPhone, 1320x2868)

Taken by `AppUITests/TapTest.testAppStoreShots` on an iPhone 17 Pro Max simulator (standard iOS 27.2 runtime), dark appearance,
status bar set to 9:41. It runs only when `PARITY_APPSTORE_SHOTS` is set:

```
TEST_RUNNER_PARITY_SNAP_DIR=<dir> TEST_RUNNER_PARITY_APPSTORE_SHOTS=1 xcodebuild test ... -only-testing:AppUITests/TapTest/testAppStoreShots
```

The debug-only `-ParityDemo <best moves> <detours> <best moves after>` argument plays today's board as a person would, so scores,
streaks and stats are real: a week of past days is played first, with a few moves the wrong way (2 to 6 over par).

1. `appstore-1-board.png`: today's board under way, one wrong-way step on the path
2. `appstore-2-move.png`: a tile picked up, its squares lit
3. `appstore-3-results.png`: a win, 2 over par, 8-day streak
4. `appstore-4-stats.png`: statistics
5. `appstore-5-howto.png`: how to play
