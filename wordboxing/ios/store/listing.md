# Word Boxing on the App Store: listing

Prepared 2026-12-10 for App Store Connect. The same text is in `listing.json`, which is what gets entered.

**Name:** Word Boxing by GameShelf
**Subtitle** (30 max): Jab letters, land the knockout
**Promotional text** (170 max): Hide a five-letter word, jab letters to uncover your opponent's, and throw the knockout first. Box the computer, a friend on one phone, or players online.
**Keywords** (100 max): word game,word duel,guess the word,five letter,versus,multiplayer,pass and play,boxing,game shelf
**Support URL:** https://gameshelf.co/  ·  **Marketing URL:** https://gameshelf.co/wordboxing/  ·  **Privacy policy:** https://gameshelf.co/privacy/
**Copyright:** 2026 runMast LLC
**Category:** Games, with Word and Board  ·  **Price:** Free
**Content rights:** no third-party content
**Build:** 6 (1.0). Version 1.0, resubmitted: build 3 was pulled from review on 2026-12-10 (David) so the first release has ring names the game gives (PR #104) and refused slurs as secret words (PR #105), instead of typed ring names. Build 6 (1.0) is from main b3a7a3f, after both merged.

**Description:**

Word Boxing is a word duel from Game Shelf. You and your opponent each hide a five-letter word. Take turns jabbing letters to uncover theirs, then throw the knockout before they work out yours.

How it works
• Each corner picks a secret five-letter word. Letters score points like a word game, and the lower total swings first.
• On your turn, tap a letter to jab. Every copy of it in their word is uncovered. Then it's their swing.
• Any letter of their word that's also in yours shows from the start.
• Think you know it? Hold the knockout button, fill in the blanks and throw it. Right wins the round. Wrong loses it.
• Win two rounds to win the match.
• Advanced: plan all three words up front, and no letter can be in two of them.

Ways to play
• Spar the computer at three levels: Rookie, Contender and Champ
• Pass & Play on one phone, with a hold-to-reveal hand-off so nobody peeks
• Box online as a guest with a ring name the game gives you: invite a friend with a code, or take an open match. Your rating rises and falls with every fight, against players on the app and on gameshelf.co

Also in Word Boxing
• Leaderboards and achievements in Game Center
• Win streaks and a record against the computer
• Share your result without giving away the words
• Haptics you can feel on every punch, and a dark design that's easy on the eyes
• No ads, nothing to buy, and no sign-up, even for online play

Word Boxing is one of the games at Game Shelf (gameshelf.co).

## App Privacy

Not "Data Not Collected": online play keeps data on Word Boxing's server. Nothing is used for tracking.

| Data type | What | Linked to the player | Used for tracking | Purpose |
|---|---|---|---|---|
| Identifiers > User ID | The ring name the game gives (like Swift Fox 42; players don't type it), the anonymous Firebase guest account ID, and a random install code the app makes (not a device or advertising ID). | Yes | No | App Functionality |
| User Content > Gameplay Content | Online rating, wins, losses, streaks, the last 20 online matches, and each online game's secret words, guesses, score and connection times. | Yes | No | App Functionality |

- **Not collected:** No contact info, location, contacts, health, financial info, browsing or search history, purchases, usage data, diagnostics or device ID. Game Center is Apple's own and is not declared by the developer.
- **The install code:** The install code is a random string the app makes and keeps in its own storage; it is gone when the app is deleted. It is not a device-level or advertising identifier, so it is declared under User ID, not Device ID.
- **Deleting it:** In the app: Menu > Delete my online profile (rating record, leaderboard row and guest account). Finished online game records are not deleted by it; a player can ask support@gameshelf.co.

In one paragraph: Playing the computer and Pass & Play sends nothing anywhere. Online play is the only part that sends data, and only after the player steps into the ring. It goes to Google Firebase (Word Boxing's database), and is linked to an anonymous guest account with no email, name or phone number: the ring name, a random install code the app makes, the guest account's ID, the online rating, wins, losses and streaks, the last 20 online matches (opponents' names and ratings), and each online game (both players' secret words, every guess, the score, and when each player was last connected). Other online players see the ring name, rating and record on the leaderboard and in open matches, and can read the games they're in. Nothing is used for tracking, advertising or analytics, and nothing is shared with anyone else. Menu > Delete my online profile removes the rating record, the leaderboard row and the guest account; finished game records, which carry the ring name, words and guesses, are not deleted at the moment, as the privacy policy says. Game Center scores and achievements go to Apple, under Apple's own policy.

## Age rating

None / No to every question (`all-none`).

No user-generated content: ring names are given by the game from fixed word lists (and the database accepts only that form), there is no chat, and secret words must be dictionary words with slurs and crude words refused. So every age-rating answer is None / No.

## App Review notes

No sign-in is needed. On the home screen, tap Spar the computer, then Ding ding! Pick a secret five-letter word (or let the die pick one), tap letters to jab, and hold the red knockout button to guess the other word. Win two rounds to win the match. Pass & Play works the same on one phone, and a hold-to-reveal screen keeps each word private between turns.

Online play: tap Box online, then Step into the ring. The game gives you a ring name like Swift Fox 42 (tap New name to roll another); there is nothing to type. The app makes an anonymous guest account, with no email. To play a full online match alone, use two devices, or this iPhone and a web browser at https://gameshelf.co/wordboxing/ (also a guest with a given ring name). On one, tap Invite a friend to get a five-letter code. On the other, type the code in the CODE box and tap Join. Or tap Start one under Find a match, and the match shows on the other device's list. Ratings change only in online matches.

Game Center is optional. It asks to sign in only after the first finished match, or from Menu > Game Center leaderboards. Menu > Delete my online profile removes the online profile and the guest account.

ANSWERS TO APP REVIEW'S QUESTIONS (Guideline 2.1)
Purpose and audience: Word Boxing is a free two-player word game for teens and adults, a cross between a guessing game and a boxing match: each player hides a five-letter word and guesses letters in the other's. It can be played against the computer, by two people on one phone, or online against another player.
External services: matches against the computer and Pass & Play need no connection. Online play uses Google Firebase (an anonymous guest sign-in, with no email or personal details, and a realtime database for matches, ring names and ratings). Players on the web at gameshelf.co/wordboxing use the same service. Apple's Game Center is optional (leaderboards and achievements). Links open gameshelf.co and the privacy policy in Safari.
User content: none. Players never type anything other players see. The game gives each online player a ring name (an adjective, an animal and a number, like Swift Fox 42) from fixed word lists, and the server accepts only names in that form. There is no chat or messaging. Secret words must be dictionary words, and slurs and crude words are refused. Menu > Delete my online profile removes the rating and guest account from our server.
Protected third-party material: none. The word lists are our own.
Regional differences: none. The app works the same in every country where it is offered.
Regulated industry: not applicable.
In-App Purchases: none. The app is free, with no ads and nothing to buy.

## Screenshots (6.9-inch iPhone, 1320x2868)

Taken by `AppUITests/TapTest.testAppStoreShots` on an iPhone 17 Pro Max simulator, dark appearance, status bar set to 9:41.
It runs only when `WB_APPSTORE_SHOTS` is set, and plays real matches against the computer and on one phone, nothing online:

```
TEST_RUNNER_WB_SNAP_DIR=<dir> TEST_RUNNER_WB_APPSTORE_SHOTS=1 xcodebuild test ... -only-testing:AppUITests/TapTest/testAppStoreShots
```

The unsigned simulator build has no App Group, so the debug-only `-WordBoxingStoreShots` switch saves the Game Shelf result
in the app's own folder; the finish screen then shows "Saved ✓", as a signed build does.

1. `appstore-1-fight.png`: a fight under way against the computer
2. `appstore-2-knockout.png`: holding the knockout and filling in a guess
3. `appstore-3-finish.png`: a win, 2–0 over the Rookie
4. `appstore-4-plan.png`: Pass & Play, Advanced: planning three words
5. `appstore-5-howto.png`: how to play
