package com.runmast.parity

import com.runmast.parity.data.Store
import com.runmast.parity.engine.*
import org.junit.Assert.*
import org.junit.Test

/** The rules and bookkeeping, as the iPhone app's GameTests.swift. */
class GameTest {
    private fun solve(g0: Game, t: Table, byAnswer: Boolean = false): Game {
        var g = g0
        while (!g.over) g = g.play(t.bestMove(g.board)!!, t, byAnswer)!!.first
        return g
    }

    /** The tables are built when the app opens, so they must be quick. */
    @Test fun tableBuildTime() {
        val t0 = System.nanoTime()
        val t = Table(Rules.hard)
        val secs = (System.nanoTime() - t0) / 1e9
        println("TABLE BUILD: %.2f s for ${t.byDist.size} boards".format(secs))
        assertTrue("took $secs s", secs < 3)
    }

    @Test fun rankRoundTrips() {
        for (r in 0 until Parity.BOARD_COUNT step 997) assertEquals(r, Parity.rank(Parity.unrank(r)))
        assertEquals(0, Parity.rank(Parity.goal))
        val b = ByteArray(9)
        for (r in 0 until Parity.BOARD_COUNT step 1013) { Parity.unrank(r, b); assertEquals(r, Parity.rank(b)) }
    }

    @Test fun rules() {
        // 3 and 2 side by side swap; 3 and 7 add to 10 and trade from anywhere.
        val s = listOf(7, 2, 3, 4, 6, 1, 9, 8, 5)
        assertEquals(setOf(1, 0), Parity.partners(2, s, Rules.hard).map { it.other(2) }.toSet())
        // Easy: the 5 jumps to the center from anywhere.
        assertTrue(Parity.legalSwaps(s, Rules.easy).any { it.reason == Reason.Jump && it.involves(8) && it.involves(4) })
        assertFalse(Parity.legalSwaps(s, Rules.hard).any { it.reason == Reason.Jump })
        // Vertical neighbors that differ by 1.
        val v = listOf(1, 2, 4, 6, 5, 3, 7, 8, 9)
        assertTrue(Parity.legalSwaps(v, Rules.hard).any { it.a == 2 && it.b == 5 && it.reason == Reason.Vertical(4) })
    }

    /** The invariant from the website's BFS bug: every solvable board that isn't home has a legal move one closer. */
    @Test fun everyBoardHasAMoveHome() {
        for (rules in Rules.entries) {
            val t = Tables.get(rules)
            var stuck = 0
            for (i in 1 until t.byDist.size step 37) if (t.bestMove(Parity.unrank(t.byDist[i])) == null) stuck++
            assertEquals("$rules: boards with no move closer", 0, stuck)
        }
    }

    @Test fun playUndoRedo() {
        val t = Tables.get(Rules.easy)
        var g = Game(Kind.Free, Rules.easy, t.pick(6) { 0.5 })
        assertEquals(6, g.distance)
        val m = t.bestMove(g.board)!!
        val (g1, delta) = g.play(m, t)!!
        assertEquals(-1, delta); g = g1
        assertEquals(1, g.moves)
        g = g.undo()!!
        assertEquals(0, g.moves); assertEquals(1, g.redoable)
        g = g.redo()!!
        assertEquals(5, g.distance)
        // A new move after going back drops what came after.
        g = g.undo()!!
        val other = g.legalSwaps().first { !(it.a == m.a && it.b == m.b) }
        g = g.play(other, t)!!.first
        assertEquals(0, g.redoable); assertEquals(1, g.lineLength)
        // An illegal swap is refused.
        val legal = g.legalSwaps().map { it.a * 9 + it.b }.toSet()
        val bad = (0 until 9).flatMap { i -> (i + 1 until 9).map { i to it } }.first { (it.first * 9 + it.second) !in legal }
        assertNull(g.play(Swap(bad.first, bad.second, Reason.Jump), t))
    }

    @Test fun solveByHints() {
        val t = Tables.get(Rules.hard)
        val g = solve(Game(Kind.Free, Rules.hard, t.pick(30) { 0.25 }), t)
        assertEquals(30, g.moves)
        assertTrue(g.perfect)
        assertEquals("Perfect", g.headline)
        assertNull("a finished board stays finished", g.undo())
    }

    @Test fun lessonsAreScriptedRight() {
        val t = Tables.get(Rules.easy)
        for ((n, lesson) in Lessons.all.withIndex()) {
            var g = Game(Kind.Lesson(n), Rules.easy, Deal(lesson.board, t.distance(lesson.board)))
            for (step in lesson.steps) {
                val ok = g.legalSwaps().firstOrNull { setOf(it.a, it.b) == setOf(step.move.first, step.move.second) }
                assertNotNull("lesson $n: ${step.tell} isn't a legal move", ok)
                g = g.play(ok!!, t)!!.first
            }
            assertTrue("lesson $n ends at home", g.over)
        }
    }

    @Test fun streakCountsDaysInARow() {
        val t = Tables.get(Rules.easy)
        var stats = Stats()
        fun solveDaily(d: DayKey) { stats = stats.record(solve(Game(Kind.Daily(d), Rules.easy, Daily.deal(d, Rules.easy, t)), t), Level.easy) }
        val d = DayKey(2026, 12, 1)
        solveDaily(d); solveDaily(d.adding(1)); solveDaily(d.adding(2))
        assertEquals(3, stats.streak)
        solveDaily(d.adding(4))   // a missed day
        assertEquals(1, stats.streak)
        assertEquals(3, stats.maxStreak)
        assertEquals(4, stats.perfect)
        assertEquals(0, stats.liveStreak(d.adding(6)))
    }

    @Test fun starterLadderAndSuggestions() {
        val t = Tables.get(Rules.easy)
        var stats = Stats()
        for (step in Level.starterLadder.indices) {
            val g = solve(Game(Kind.Starter(step), Rules.easy, t.pick(Level.starterLadder[step]) { 0.1 }), t)
            stats = stats.record(g, Level.starter)
            val s = stats.suggestion(g, Level.starter)
            assertEquals(if (step == Level.starterLadder.size - 1) Level.easy else null, s?.to)
        }
        assertTrue(stats.starterDone)
    }

    @Test fun shownBoardsDontCount() {
        val t = Tables.get(Rules.easy)
        val g = solve(Game(Kind.Daily(DayKey(2026, 12, 9)), Rules.easy, t.pick(5) { 0.3 }), t, byAnswer = true)
        assertFalse(g.won)
        val stats = Stats().record(g, Level.easy)
        assertEquals(0, stats.solved)
        assertEquals(1, stats.dist["shown"])
        assertEquals("Shown, not solved", g.headline)
    }

    @Test fun shareTextMatchesTheWebsite() {
        val t = Tables.get(Rules.easy)
        val d = DayKey(2026, 12, 9)
        val g = solve(Game(Kind.Daily(d), Rules.easy, Daily.deal(d, Rules.easy, t)), t)
        assertEquals("🔢 Parity #79 · Easy\n16 moves · par 16 🌟 perfect\nNine tiles, three rules, a new board every day.\nTry it: https://gameshelf.co/parity/", g.shareText)
    }

    /** A saved game comes back the same (the board in progress survives the app being closed). */
    @Test fun gameRoundTripsThroughJson() {
        val t = Tables.get(Rules.easy)
        var g = Game(Kind.Daily(DayKey(2026, 12, 9)), Rules.easy, t.pick(8) { 0.4 })
        g = g.play(t.bestMove(g.board)!!, t)!!.first.noteHint()
        val back = Store.json.decodeFromString(Game.serializer(), Store.json.encodeToString(Game.serializer(), g))
        assertEquals(g, back)
        for (k in listOf(Kind.Free, Kind.Starter(2), Kind.Lesson(1))) {
            val x = g.copy(kind = k)
            assertEquals(x, Store.json.decodeFromString(Game.serializer(), Store.json.encodeToString(Game.serializer(), x)))
        }
    }
}
