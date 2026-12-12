# Quotle on the App Store: listing

Written 2026-12-10 for the Slate session (local_77cf5532), which enters it through the App Store Connect API. App Privacy is answered on the website.
The machine-readable copy is `listing.json` next to this file.

**Name:** Quotle by GameShelf
**Subtitle** (30 max): Who said it? A daily quote
**Promotional text** (170 max): One quote a day, the same for everyone. Name who said it in 4 tries, watch out for famous mix-ups, then read where the words really come from.
**Keywords** (100 max): quotes,who said it,daily puzzle,trivia,history,famous quotes,misattributed,authors,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/quotle/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Games, with Trivia and Word  ·  **Price:** Free, all countries and regions, as Slate
**Build:** 6 (1.0.0): the newest, with everything merged through PR 80 (the Game Shelf link). No new build is needed: this PR's changes are debug-only.
**Game Center:** 3 leaderboards (quotle.daily.easy, quotle.daily.hard, quotle.streak) and 8 achievements, to add to version 1.0

**Description:**

Quotle is a daily quote game from Game Shelf.

Every day there's one quote, the same for everyone. Your job is to name who said it, in 4 tries.

How it works
• Tap Who Said It and pick from a list of people sorted by era. No typing.
• Every miss is a clue: you see whether that person matches on gender, field (literature, science, politics…) and era. What you've learned stays on the What You Know card.
• In Easy mode, each miss takes people who can't be the answer off the list, and you get a fact after 2 misses and a place after 3. Hard mode leaves you on your own.
• Watch for popular mix-ups. Some quotes get pinned on the wrong person all the time. Guess one of them and you're told so, with a free clue, and it doesn't use a try.
• Win to earn quills, then spend them on the first letter of the name or on narrowing it down to five people.

After the game
• Read the story behind the quote from quotle.info: where the words really come from, who they get wrongly credited to, and why.
• Hold the quote to hear it read aloud.

Also in Quotle
• A new quote every day, and earlier days to practice
• Stats, streaks, and daily leaderboards and achievements in Game Center
• An optional daily reminder, only if you haven't played yet
• Share your result without giving away the answer
• Haptics you can feel as you play, and a dark design that's easy on the eyes
• No ads, no sign-up, nothing to buy

Quotle is one of the daily games at Game Shelf (gameshelf.co).

## What leaves the phone (for App Privacy)

Quotle fetches two kinds of public files from quotle.info (runMast's own site, hosted on GitHub Pages): the daily schedule, https://quotle.info/data/game/feed.json, each time the app comes to the front, and the research record for a quote, https://quotle.info/data/quotes/<quote>.json, for the quote you're playing and the next six days' quotes, so they work offline. These are plain downloads: they carry no account, no identifier and no game results, and quotle.info sets no cookies. Like any web request they reach GitHub's servers with the phone's IP address and a standard iOS user agent. Nothing else leaves the phone, except: if the player signs in to Game Center (optional, offered after the first finished game), their daily tries and best streak go to Apple's Game Center leaderboards and their achievements to Game Center, linked to their Game Center account. Stats, streaks, quills and settings stay on the phone; results are saved for the Game Shelf app in a shared folder on the phone, not sent anywhere. Read-aloud uses the phone's own voice, and the reminder is a notification scheduled on the phone. Links to quotle.info and gameshelf.co open in Safari only when tapped. No analytics, no ads, no tracking.

## Notes for App Review

No sign-in is needed. Each day has one quote; tap Who Said It, pick a person from the list (sorted by era) and tap Guess. You have 4 tries. A wrong guess shows whether that person matches the answer on gender, field and era. Guessing someone the quote is famously misattributed to shows "Popular mix-up!" and doesn't use a try. Holding a clue button (First letter, Down to five) spends quills, which you earn by winning. When the game ends, the results show the answer and the story behind the quote, downloaded from quotle.info, our own research site; without a connection a shorter note about the author shows instead. Game Center is optional: the app offers it only after the first finished game, and everything works without it. Holding the quote reads it aloud with the phone's voice. For a quick look, today's answer is shown on the results after you tap Give Up.

## Age rating

Every answer None / No, as Slate. The quotes are well-known lines from writers, leaders, scientists and artists; a few mention war or death in passing, as literature does, with nothing graphic.

## Content rights

Decision for David: the App Store asks whether the app shows third-party content. Quotle shows short quotations from public figures (most historical, some modern), each with its source; the research is runMast's own quotle.info. Suggested answer: yes, it contains third-party content, and we have the rights to use it (short quotations, attributed and sourced).

## Screenshots (6.9-inch iPhone, 1320x2868)

Taken by `AppUITests/TapTest.testAppStoreShots` on an iPhone 17 Pro Max simulator (standard iOS 27.2 runtime; the iPhone Duo's
screen is the wrong shape), dark appearance, status bar set to 9:41, silent (`-QuotleSilent`). It runs only when
`QUOTLE_APPSTORE_SHOTS` is set, under the shared simulator lock:

```
TEST_RUNNER_QUOTLE_SNAP_DIR=<dir> TEST_RUNNER_QUOTLE_APPSTORE_SHOTS=1 /usr/bin/lockf -t 7200 "$HOME/Library/Application Support/servicehouse/sim-test.lock" \
  xcodebuild test -project App/App.xcodeproj -scheme App -destination id=<quotle-shots UDID> CODE_SIGNING_ALLOWED=NO \
  -only-testing:AppUITests/TapTest/testAppStoreShots
```

The game is online for these, so the mix-up and the story are quotle.info's real records. Debug-only switches:
`-QuotleDemo <wrong guesses>` plays a day as a player would (that many wrong guesses, then the right one), and
`-QuotleShelfSaved` shows the signed build's "Saved for Game Shelf" (the unsigned simulator build can't reach the shared folder).
A week of past days (3 to 9 Dec 2026) is played first, so stats and the streak are real: wins in 2, 3, 1, 2, 4, 2 and 3 guesses.

Quote attribution is the game's point, so no picture shows a wrong name as the author: a wrong guess is crossed out, the
mix-up card says "Not Socrates … it isn't theirs", and the fact-check lists the usual wrong credits under "What usually goes wrong".

1. `appstore-1-guess.png`: today's quote (10 Dec 2026, Lewis Carroll) after a first wrong guess, Charles Darwin, and what it tells you
2. `appstore-2-mixup.png`: a popular mix-up (18 Nov 2026, Marcus Aurelius; quotle.info lists Socrates as a false credit)
3. `appstore-3-results.png`: the win (got it in 2, 8-day streak) and the story from quotle.info
4. `appstore-4-picker.png`: Who said it?, the list of people by era, already narrowed by the first guess
5. `appstore-5-stats.png`: statistics
