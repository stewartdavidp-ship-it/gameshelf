package com.runmast.rungs

import com.runmast.rungs.data.ShelfPayload
import com.runmast.rungs.engine.*
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import java.time.Instant

/** The rules, played on real puzzles with made-up moves (the iPhone app's GameTests). Each test names the website function it copies. */
class GameTest {
    companion object {
        @BeforeClass @JvmStatic fun book() { PuzzleBook.shared = File(System.getProperty("rungs.puzzles")!!).inputStream().use(PuzzleBook::load) }
    }

    private val day = DayKey(2026, 3, 1)
    private fun sizes() = Game.tutorial(day)
    private fun stack(g: Game, pairs: List<List<Int>>) { for (p in pairs) assertNotNull("pair $p", g.pair(p[0], p[1])) }
    private fun winning(g: Game) = g.puzzle.order.map { g.puzzle.pairs[it] }

    @Test fun tutorialIsSizes() {
        val g = sizes()
        assertEquals("Sizes", g.puzzle.stackName)
        assertEquals(listOf("SMALL TALK", "MEDIUM RARE", "LARGE PRINT", "JUMBO JET"),
            g.puzzle.order.map { g.puzzle.pairs[it].joinToString(" ") { id -> g.puzzle.word(id) } })
        assertEquals(8, g.dealt.size)
        assertFalse(g.counts)
    }

    @Test fun pairsLandOnTheLowestOpenRung() {
        val g = sizes()
        assertEquals(0, g.pair(1, 2)); assertEquals(1, g.pair(3, 4))
        assertNull("a word already on a rung can't pair again", g.pair(1, 5))
        assertNull("a word can't pair with itself", g.pair(5, 5))
        assertEquals(4, g.free.size)
        assertTrue(g.unstack(0))
        assertEquals("the rungs above drop down", listOf(3, 4), g.rungs[0])
        assertNull(g.rungs[3])
        assertEquals(1, g.pair(1, 2))
    }

    @Test fun stackLastPairOnlyWithTwoLeft() {
        val g = sizes()
        assertNull(g.stackLastPair())
        stack(g, listOf(listOf(1, 2), listOf(3, 4), listOf(5, 6)))
        assertEquals(3, g.stackLastPair())
        assertTrue(g.full)
        assertNull(g.pair(1, 2))
    }

    @Test fun moveFlipAndReset() {
        val g = sizes()
        stack(g, listOf(listOf(1, 2), listOf(3, 4), listOf(5, 6), listOf(7, 8)))
        assertTrue(g.move(3, 0))
        assertEquals(listOf(listOf(7, 8), listOf(1, 2), listOf(3, 4), listOf(5, 6)), g.rungs.toList())
        assertTrue(g.move(0, 3))
        assertEquals(listOf(listOf(1, 2), listOf(3, 4), listOf(5, 6), listOf(7, 8)), g.rungs.toList())
        assertTrue(g.flip(2)); assertEquals(listOf(6, 5), g.rungs[2])
        assertTrue(g.reset()); assertEquals(0, g.filledCount); assertFalse(g.reset())
        val h = sizes(); h.pair(1, 2)
        assertFalse("can't move onto an empty rung", h.move(0, 2))
    }

    @Test fun winFirstTry() {
        val g = sizes()
        stack(g, winning(g))
        val c = g.climb()!!
        assertTrue(c.won); assertEquals(4, c.inPlace)
        assertTrue(g.won && g.over)
        assertEquals(1, g.tries); assertTrue(g.perfect)
        assertEquals("🟩⬛⬛⬛", g.grid)
        assertNull(g.climb()); assertFalse(g.flip(0))
    }

    @Test fun wrongPairsAreMarked() {
        val g = sizes()
        stack(g, listOf(listOf(1, 2), listOf(3, 5), listOf(4, 6), listOf(7, 8)))
        val c = g.climb()!!
        assertFalse(c.allPairs)
        assertEquals(listOf(true, false, false, true), c.pairOnRung.map { it != null })
        assertEquals(0, c.inPlace); assertEquals(1, g.attemptsUsed); assertFalse(g.pairsFound)
        assertEquals(listOf(true, false, false, true), (0..3).map(g::mark))
        assertTrue(g.full)
        assertTrue(g.flip(0)); assertEquals(true, g.mark(0))
        assertTrue(g.move(0, 3)); assertEquals(true, g.mark(3))
    }

    @Test fun rightPairsWrongOrder() {
        val g = sizes()
        val w = winning(g)
        stack(g, listOf(w[1], w[0], w[2], w[3]))
        val c = g.climb()!!
        assertTrue(c.allPairs); assertEquals(2, c.inPlace); assertFalse(c.won)
        assertTrue(g.pairsFound); assertTrue(g.canGuessLadder)
        assertTrue(g.move(1, 0))
        assertTrue(g.climb()!!.won)
        assertEquals(2, g.tries); assertFalse(g.perfect); assertEquals("🟩🟩⬛⬛", g.grid)
    }

    @Test fun ladderGuessIsFree() {
        val g = sizes()
        assertFalse(g.guessLadder(0))
        val w = winning(g)
        stack(g, listOf(w[1], w[0], w[2], w[3]))
        g.climb()
        assertFalse(g.guessLadder(2)); assertEquals(listOf(2), g.wrongChoices)
        assertFalse(g.guessLadder(2)); assertEquals(1, g.attemptsUsed)
        assertTrue(g.guessLadder(0)); assertTrue(g.ladderFound); assertFalse(g.canGuessLadder)
        assertEquals(setOf(0, 1, 2, 3), g.choiceOrder.toSet()); assertEquals("Sizes", g.choiceNames[0])
        g.move(1, 0); g.climb()
        assertTrue(g.won); assertTrue(g.usedHelp); assertFalse(g.perfect)
        assertEquals("2/4 · 💡", g.scoreLine(1))
    }

    @Test fun hintOnceAndMarksResult() {
        val g = sizes()
        assertTrue(g.useHint()); assertFalse(g.useHint()); assertTrue(g.hasStarted)
        stack(g, winning(g)); g.climb()
        assertEquals(1, g.tries); assertFalse(g.perfect)
        assertEquals("1/4 · 💡 · 🔥3", g.scoreLine(3))
    }

    @Test fun loseAfterFourTries() {
        val g = sizes()
        stack(g, listOf(listOf(1, 3), listOf(2, 4), listOf(5, 7), listOf(6, 8)))
        for (n in 1..4) { assertNotNull(g.climb()); assertEquals(n, g.attemptsUsed) }
        assertTrue(g.over); assertFalse(g.won); assertEquals(4, g.tries)
        assertEquals("🟥🟥🟥🟥", g.grid); assertEquals("X/4", g.scoreLine(0))
        assertFalse(g.unstack(0)); assertNull(g.pair(1, 2))
    }

    @Test fun shareText() {
        val g = Game.daily(day)
        stack(g, winning(g)); g.climb()
        assertEquals("🪜 Rungs #${g.puzzleNumber} ✅\n🟩⬛⬛⬛ 1/4 · 🔥5\nPair the words, find the hidden ladder.\nTry it: https://gameshelf.co/rungs/", g.shareText(5))
        val l = Game.daily(day)
        val p = l.puzzle.pairs
        stack(l, listOf(listOf(p[0][0], p[1][0]), listOf(p[0][1], p[1][1]), listOf(p[2][0], p[3][0]), listOf(p[2][1], p[3][1])))
        repeat(4) { l.climb() }
        assertTrue(l.shareText(0).startsWith("🪜 Rungs #${l.puzzleNumber} ❌\n🟥🟥🟥🟥 X/4\n"))
    }

    private fun won(d: DayKey, tries: Int = 1): Game {
        val g = Game.daily(d)
        val w = winning(g)
        if (tries == 1) stack(g, w) else {
            stack(g, listOf(w[1], w[0], w[2], w[3]))
            repeat(tries - 1) { g.climb() }
            g.move(1, 0)
        }
        g.climb()
        assertTrue(g.won)
        return g
    }

    private fun lost(d: DayKey): Game {
        val g = Game.daily(d)
        val p = g.puzzle.pairs
        stack(g, listOf(listOf(p[0][0], p[1][0]), listOf(p[0][1], p[1][1]), listOf(p[2][0], p[3][0]), listOf(p[2][1], p[3][1])))
        repeat(4) { g.climb() }
        assertTrue(g.over && !g.won)
        return g
    }

    @Test fun statsStreaksAndDistribution() {
        val s = Stats()
        s.record(won(day)); s.record(won(day.adding(1), tries = 3))
        assertEquals(2, s.currentStreak)
        s.record(won(day.adding(1))); assertEquals("a day counts once", 2, s.gamesPlayed)
        s.record(won(day.adding(3))); assertEquals(1, s.currentStreak); assertEquals(2, s.maxStreak)
        s.record(lost(day.adding(4))); assertEquals(0, s.currentStreak)
        assertEquals(mapOf("1" to 2, "2" to 0, "3" to 1, "4" to 0, "X" to 1), s.dist.toMap())
        assertEquals(3, s.gamesWon); assertEquals(5, s.totalAttempts); assertEquals(75, s.winPercent)
        assertEquals(false, s.history[day.adding(4).toString()]?.won)
        val t = Stats(); t.record(won(day))
        assertEquals(1, t.liveStreak(day.adding(1))); assertEquals(0, t.liveStreak(day.adding(2)))
    }

    @Test fun practiceNeverCounts() {
        val s = Stats()
        val g = Game.daily(day, practice = true)
        stack(g, winning(g)); g.climb()
        s.record(g); assertEquals(0, s.gamesPlayed)
        val p = PracticeStats(); p.record(g)
        assertEquals(1, p.played); assertEquals(1, p.won)
    }

    @Test fun shelfPayload() {
        val s = Stats()
        val g = won(day, tries = 2)
        s.record(g)
        val p = ShelfPayload.of(g, s, "1.0.0", Instant.parse("2026-03-02T03:30:00Z"))
        assertEquals("rungs", p.gameId); assertEquals("🪜", p.gameIcon); assertEquals("rungs.game", p.gameUrl)
        assertEquals("android-app", p.source); assertEquals("2026-03-01", p.date)
        assertEquals("the website keys puzzleId by the UTC date", "2026-03-02", p.puzzleId)
        assertEquals(2, p.result.attempts); assertEquals(4, p.result.maxAttempts); assertFalse(p.result.perfect)
        assertEquals(g.puzzle.stackName, p.meta.stackName); assertEquals(g.shareText(1), p.shareText)
        val json = Json.encodeToString(ShelfPayload.serializer(), p)
        assertTrue(json, json.contains("\"timestamp\":\"2026-03-02T03:30:00.000Z\""))
        assertTrue(json, json.contains("\"source\":\"android-app\""))
    }

    @Test fun achievements() {
        val s = Stats()
        val g = won(day); s.record(g)
        val ids = Earned.of(g, s).toMap()
        assertEquals(100, ids[Earned.Achievement.first_climb]); assertEquals(100, ids[Earned.Achievement.first_try])
        assertNull(ids[Earned.Achievement.last_try]); assertNull(ids[Earned.Achievement.named_ladder])
        assertEquals(16, ids[Earned.Achievement.all_kinds]); assertEquals(14, ids[Earned.Achievement.streak_7])
        assertTrue(Earned.of(lost(day.adding(1)), Stats()).isEmpty())
        assertTrue(Earned.of(won(day.adding(2), tries = 4), s).any { it.first == Earned.Achievement.last_try })
    }

    @Test fun gameSurvivesSaving() {
        val g = sizes()
        stack(g, listOf(listOf(1, 3), listOf(2, 4))); g.useHint()
        val back = Json.decodeFromString(Game.serializer(), Json.encodeToString(Game.serializer(), g))
        assertEquals(g.rungs.toList(), back.rungs.toList()); assertTrue(back.hintUsed); assertEquals(g.dealt, back.dealt)
    }

    @Test fun todayLink() {
        assertTrue(MainActivity.isTodayLink("gameshelf-rungs://today"))
        assertTrue(MainActivity.isTodayLink("GAMESHELF-RUNGS://Today"))
        assertTrue(MainActivity.isTodayLink("gameshelf-rungs://"))
        assertFalse(MainActivity.isTodayLink("gameshelf-rungs://stats"))
        assertFalse(MainActivity.isTodayLink("gameshelf-slate://today"))
        assertFalse(MainActivity.isTodayLink("https://gameshelf.co/rungs"))
    }
}
