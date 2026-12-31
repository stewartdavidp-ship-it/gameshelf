# Game Shelf on the App Store: listing

For the App Store Connect API entry (done centrally by the Slate session). The same fields are in `listing.json`.

**Name:** Game Shelf: Puzzle Tracker
**Subtitle** (30 max, 29): Every daily puzzle, one shelf
**Promotional text** (170 max, 160): Play Slate, Parity, Rungs or Quotle and your result lands on your shelf by itself. Paste a score from any other daily puzzle and keep every streak in one place.
**Keywords** (100 max, 97): daily puzzle,streak,tracker,word game,brain games,puzzle log,scores,stats,widget,logic,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/app/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Entertainment primary; Games secondary, with Puzzle and Word. Game Shelf tracks games rather than being one, so Entertainment is the primary category (a reviewer could call Games misleading). Games, with Puzzle and Word, is the secondary so puzzle players still find it.
**Price:** Free
**Age rating:** Every question answered None / No. The app has no web view of its own: links open in Safari or the linked app.
**Content rights:** No third-party content. Discover shows only the names of other web games and links to them.
**Build:** 2 (1.0.1). Build 2 (1.0.1, built from dccd3c5 on 2026-12-28). Since build 1: Play opens a game's own app, or its App Store page when it isn't installed (c4f65db, with the LSApplicationQueriesSchemes list from 8fbafe6); shared results end with a Try it: link (4883706); the bundled game list has 59 games (PR 129).

**What's New (1.0.1):**
• Play opens a game's own app, or its App Store page when it isn't installed. Word Boxing now opens in its app.
• Shared results end with a link so friends can try the game.
• Discover lists 17 more daily games from NYT, LinkedIn, Merriam-Webster and Britannica.
**Game Center:** 1 leaderboard (gameshelf.shelf_streak, Longest Shelf Streak) and 6 achievements, with pictures, made by ios.py standup.

**Description:**

Game Shelf keeps all your daily puzzles in one place: what you've played today, what's left, and how long your streaks are.

Play a Game Shelf game and your result shows up here on its own, with nothing to copy. Slate, Parity, Rungs and Quotle each save their result to your shelf when you finish. For any other daily puzzle, copy its share text and tap Paste.

Today
• Your shelf for the day: every game you follow, played or not
• A daily goal ring, and one tap to open a game you haven't played
• Share your whole day as one message

History
• A calendar of every day you played, with your shelf streak
• For each game: games played, solve rate, current and best streak, and tries to solve
• Tap any day to see everything you played

Discover
• More than 40 daily word, number, geography and trivia games
• Add one to your shelf with a tap, and see what's new since your last visit

Also in Game Shelf
• A Home Screen and Lock Screen widget with today's shelf and your streak
• An optional evening reminder, only if your shelf isn't done
• A Game Center leaderboard for your longest shelf streak, and achievements
• No ads, no sign-up, nothing to buy. Your results stay on your phone.

Game Shelf is the home of the daily games at gameshelf.co.

## Privacy

Game Shelf collects no personal data and has no accounts, analytics, ads or tracking. The only thing it downloads is the list of games for Discover (https://gameshelf.co/app/catalog.json), a plain request that carries nothing about the player. Results stay on the phone: Slate, Parity, Rungs and Quotle write them into a folder the apps share on the device (an App Group), and the widget reads the same folder. The app reads the clipboard only when the player taps iOS's own Paste button, and that text stays on the phone. It never reads photos or screenshots. Game Center is optional: when the player is signed in, the shelf streak and achievements go to Apple under their Game Center account. Word Boxing opens its own app (or its App Store page); the hub doesn't connect to Word Boxing's online play. Opening a game or a Discover entry hands its link to that game's app or Safari.

## Notes for App Review

No sign-in or account is needed, and nothing is for sale.

What the app does: it collects the day's results from the Game Shelf games (Slate, Parity, Rungs and Quotle, separate apps from the same developer) and from any other daily puzzle the player pastes, and shows today's shelf, streaks and history.

To see results without the other games installed: copy this text, then tap the Paste button on the Today tab (iOS's own Paste button, so there's no permission question):
Wordle 1,234 3/6

⬛🟨⬛⬛⬛
🟩🟩⬛🟩⬛
🟩🟩🟩🟩🟩
The result appears on the shelf and in History. When Slate, Parity, Rungs or Quotle is installed, its result arrives on its own after a game; there's no button for that.

Play buttons open the game's app if it's installed, otherwise its App Store page (all five are on the App Store). Discover lists other daily games on the web; the app only links to them.

Game Center is optional. The app doesn't sign in at launch; it signs in after a new result arrives or when More > Game Center is tapped, then shows a one-time card with the player's Game Center name.

The evening reminder is optional and asks for notification permission only when turned on (on Today or in More).

The widget (small, medium and Lock Screen) shows today's shelf and streak.

## Screenshots (1320x2868 (6.9-inch iPhone), dark, status bar 9:41)

Taken by `AppUITests/TapTest.testAppStoreShots` through `app/ios/tools/appstore-shots.sh` on mini2, on an iPhone 17 Pro Max
simulator (standard iOS runtime). The debug-only `-GSFixtures -GSShots` switches write three weeks of made-up results in
each game app's own file format and put only Game Shelf's own games on the shelf, so no other company's game names are in
the pictures. The test adds the widget through the springboard, on the first Home Screen page, so the test runner's own
icon (installed on the last page) isn't in the picture.

1. `appstore-1-today.png`: Today: results from Slate, Parity, Rungs and Quotle arrived on their own; 4 of 5 played, a 9-day shelf streak, Word Boxing left to play
2. `appstore-2-widget.png`: The medium widget on the Home Screen: today's shelf and streak
3. `appstore-3-history.png`: History: the month's calendar, shelf streak, best streak, and each game's record
4. `appstore-4-game.png`: One game's page (Slate): played, solve rate, streak, best, and recent results
5. `appstore-5-day.png`: A past day: every game played that day, with its result

### iPad (2064x2752, 13-inch), dark, status bar 9:41, not uploaded yet

Taken the same way on an iPad Pro 13-inch (M5) simulator. There is no Home Screen picture: an iPad's Home Screen comes with
a News widget, so other companies' headlines would be in it.

1. `appstore-ipad-1.png`: Today beside Slate's page: today's shelf and streak, and three weeks of results
2. `appstore-ipad-2.png`: History beside a past day: the month's calendar, and every game played that day
3. `appstore-ipad-3.png`: Today beside Quotle's page: how many tries each puzzle took, and recent results
4. `appstore-ipad-4.png`: More beside Your shelf: the daily goal, the reminder, and the games in order
