package com.runmast.wordboxing

import com.runmast.wordboxing.data.ShelfPayload
import com.runmast.wordboxing.engine.*
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import kotlin.random.Random

/** The rules and the computer, as the iPhone app's GameTests.swift. */
class GameTest {
    @Before fun words() = TestWords.load()

    @Test fun whoseCorner() {
        assertEquals("YOUR CORNER", com.runmast.wordboxing.ui.cornerTitle("You"))
        assertEquals("MAYA'S CORNER", com.runmast.wordboxing.ui.cornerTitle("Maya"))
    }

    @Test fun aFullMatchToTwoWins() {
        val d = Duel(Mode.beginner, "R", "B")
        assertFalse("not a word", d.pick(Corner.red, "QQQQQ"))
        assertTrue(d.pick(Corner.red, "CRANE"))
        assertEquals(Phase.Picking, d.phase)
        assertTrue(d.pick(Corner.blue, "FOGGY"))
        assertEquals(Phase.Fight, d.phase)
        assertEquals(Rules.firstTurn("CRANE", "FOGGY"), d.turn)
        val first = d.turn
        assertNull("not their turn", d.guess(first.other, 'E'))
        assertEquals(true, d.solve(first, d[first.other].word))
        assertEquals(Phase.RoundOver(first, RoundEnd.solved), d.phase)
        d.nextRound()
        assertEquals(Phase.Picking, d.phase)
        assertEquals(2, d.round)
        assertTrue(d.red.word.isEmpty() && d.blue.word.isEmpty())
        d.pick(Corner.red, "SLATE"); d.pick(Corner.blue, "BOXER")
        val t = d.turn
        assertEquals(false, d.solve(t, "WRONG"))
        assertEquals(1, d[t.other].wins)
        d.nextRound()
        d.pick(Corner.red, "PLUMB"); d.pick(Corner.blue, "WHISK")
        val u = d.turn
        d.solve(u, d[u.other].word)
        assertTrue(d.over)
        assertEquals(2, d[u].wins)
    }

    @Test fun repeatGuessIsRefused() {
        val d = Duel(Mode.beginner, "R", "B")
        d.pick(Corner.red, "CRANE"); d.pick(Corner.blue, "FOGGY")
        val a = d.turn
        assertEquals(emptyList<Int>(), d.guess(a, 'Z'))
        d.guess(a.other, 'Q')
        assertNull(d.guess(a, 'Z'))
    }

    @Test fun advancedUsesThePlan() {
        val d = Duel(Mode.advanced, "R", "B")
        assertFalse("C in two words", d.plan(Corner.red, listOf("CRANE", "CLOTH", "DOUGH")))
        assertTrue(d.plan(Corner.red, listOf("CRANE", "SPLIT", "DOUGH")))
        assertTrue(d.plan(Corner.blue, listOf("FOGGY", "WHIST", "PLUCK")))
        assertEquals(Phase.Fight, d.phase)
        d.solve(d.turn, d[d.turn.other].word)
        d.nextRound()
        assertEquals("round 2 starts by itself from the plans", Phase.Fight, d.phase)
        assertEquals("SPLIT", d.red.word)
    }

    @Test fun forfeit() {
        val d = Duel(Mode.beginner, "R", "B")
        d.pick(Corner.red, "CRANE"); d.pick(Corner.blue, "FOGGY")
        d.forfeit(Corner.red)
        assertEquals(Phase.MatchOver(Corner.blue, RoundEnd.forfeit), d.phase)
        assertEquals(2, d.blue.wins)
    }

    @Test fun botOnlyGuessesWhatItCanSeeAndMatchesEnd() {
        val rng = Random(7)
        for (level in Bot.Level.entries) {
            val bot = Bot(level)
            repeat(30) {
                val d = Duel(Mode.beginner, "You", "Bot")
                d.pick(Corner.red, Words.shared.everyday.random(rng))
                d.pick(Corner.blue, bot.pickWord(rng))
                var moves = 0
                while (d.phase == Phase.Fight && moves < 60) {
                    moves++
                    if (d.turn == Corner.red) {
                        // A dumb opponent: guesses letters in order.
                        d.guess(Corner.red, Rules.alphabet.first { it !in d.red.guessed })
                    } else when (val m = bot.move(d.view(Corner.blue), d.blue.guessed, d.blue.word, d.damage(Corner.blue), rng)) {
                        is Bot.Move.Guess -> assertNotNull("$level guessed ${m.letter} twice or out of turn", d.guess(Corner.blue, m.letter))
                        is Bot.Move.Solve -> {
                            assertTrue("$level solved with a non-word ${m.word}", Words.shared.isWord(m.word) || null !in d.view(Corner.blue))
                            d.solve(Corner.blue, m.word)
                        }
                    }
                }
                assertNotEquals("$level match ended", Phase.Fight, d.phase)
            }
        }
    }

    @Test fun botCandidatesAlwaysIncludeTheAnswer() {
        val rng = Random(99)
        repeat(200) {
            val mine = Words.shared.everyday.random(rng)
            val theirs = Words.shared.list.random(rng)
            val seen = Rules.freeReveals(mine, theirs)
            val guessed = mutableListOf<Char>()
            for (l in Rules.alphabet.shuffled(rng).take(8)) {
                if (l in mine) continue
                guessed += l
                Rules.reveal(l, theirs, seen)
            }
            val view = (0 until 5).map { if (seen[it]) theirs[it] else null }
            assertTrue("$theirs vs $mine", theirs in Bot.candidates(view, guessed, mine))
        }
    }

    @Test fun planBotMakesValidPlans() {
        val rng = Random(3)
        repeat(40) { assertTrue(Rules.checkPlan(Bot(Bot.Level.champ).pickPlan(rng)).ok) }
    }

    @Test fun shelfPayloadHasTheWebsiteShape() {
        val r = MatchResult(MatchKind.computer(Bot.Level.champ), Mode.advanced, won = true, myWins = 2, theirWins = 1, opponent = "Champ")
        val s = Stats().recording(r)
        val p = ShelfPayload.of(r, s, "1.0.0")
        assertEquals("wordboxing", p.gameId)
        assertEquals("android-app", p.source)
        assertEquals("🟩🟩🟥", p.grid)
        assertEquals("Victory 2-1", p.scoreLine)
        assertEquals(ShelfPayload.Streak(1, 1), p.streak)
        assertEquals("local", p.meta.matchType)
        assertEquals("advanced", p.meta.mode)
        assertEquals("champ", p.meta.difficulty)
        assertFalse(p.result.perfect)
        val json = Json.parseToJsonElement(Json { encodeDefaults = true }.encodeToString(ShelfPayload.serializer(), p)).jsonObject
        for (k in listOf("gameId", "gameName", "gameIcon", "gameUrl", "gameVersion", "timestamp", "date", "puzzleId", "result", "streak",
            "meta", "grid", "scoreLine", "shareText")) assertNotNull(k, json[k])
        assertTrue(p.shareText.startsWith("🥊 Word Boxing 🏆\n🟩🟩🟥\nVictory 2-1\n🎯 Advanced · vs Champ"))
    }

    @Test fun streakCountsComputerNotPassPlay() {
        var s = Stats()
        s = s.recording(MatchResult(MatchKind.computer(Bot.Level.rookie), Mode.beginner, true, 2, 0, "x"))
        s = s.recording(MatchResult(MatchKind.passPlay, Mode.beginner, false, 0, 2, "x"))
        s = s.recording(MatchResult(MatchKind.computer(Bot.Level.contender), Mode.beginner, true, 2, 1, "x"))
        assertEquals(2, s.streak)
        assertEquals(1, s.flawless)
        assertEquals(1, s.passPlay)
        assertEquals(2, s.wins)
        assertEquals(1, s.beat["rookie"])
        s = s.recording(MatchResult(MatchKind.computer(Bot.Level.champ), Mode.beginner, false, 1, 2, "x"))
        assertEquals(0, s.streak)
        assertEquals(2, s.bestStreak)
    }
}
