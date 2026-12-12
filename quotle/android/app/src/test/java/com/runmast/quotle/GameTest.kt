package com.runmast.quotle

import com.runmast.quotle.engine.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.ZoneId
import kotlin.random.Random

class GameTest {
    private val lib = Library.of(File(System.getProperty("quotle.data")!!).inputStream().use(DataFile::load))
    private val day = DayKey(2026, 3, 1)
    private fun game(mode: Mode = Mode.easy) = Game(day, lib.quoteFor(day, ZoneId.of("America/New_York")), mode)
    private fun wrong(g: Game) = lib.authors.first { it != g.quote.name && !g.alreadyGuessed(it) && it in g.candidates(lib) }

    @Test fun rightFirstTime() {
        val (g, out) = game().guess("Emily Dickinson", lib)
        assertTrue(out is Game.Outcome.Right)
        assertTrue(g.won && g.over)
        assertEquals(1, g.attempts)
        assertEquals("🟩⬜⬜⬜", g.grid)
    }

    @Test fun fourMissesEndsIt() {
        var g = game(Mode.hard)
        repeat(4) { val (n, out) = g.guess(wrong(g), lib); assertTrue(out is Game.Outcome.Wrong); g = n }
        assertTrue(g.over); assertFalse(g.won)
        assertEquals(4, g.attempts)
        assertTrue(g.guess("Emily Dickinson", lib).second is Game.Outcome.Over)
    }

    @Test fun sameNameTwiceIsNotATry() {
        val (g, _) = game().guess(wrong(game()), lib)
        val (g2, out) = g.guess(g.guesses[0].author, lib)
        assertTrue(out is Game.Outcome.AlreadyGuessed)
        assertEquals(1, g2.guesses.size)
    }

    @Test fun easyModeTrimsTheList() {
        val (g, _) = game().guess(wrong(game()), lib)
        assertTrue(g.candidates(lib).size < lib.authors.size)
        assertTrue("Emily Dickinson" in g.candidates(lib))
    }

    @Test fun aMixupCostsNothing() {
        val other = wrong(game())
        val (g, out) = game().guess(other, lib, mixups = listOf(other))
        assertTrue(out is Game.Outcome.Mixup)
        assertEquals(0, g.guesses.size)
        assertEquals(listOf(other), g.mixupsSpotted)
    }

    @Test fun quills() {
        val g = game().useFirstLetter()!!
        assertEquals("E", g.firstLetter)
        assertNull(g.useFirstLetter())
        val n = game().useNarrow(lib, Random(1))!!
        assertEquals(5, n.narrowList!!.size)
        assertTrue("Emily Dickinson" in n.narrowList!!)
        assertNull(n.useNarrow(lib))
    }

    @Test fun givingUp() {
        val g = game().giveUp()
        assertTrue(g.over); assertFalse(g.won)
        assertEquals("🟥🟥🟥🟥", g.grid)
    }

    @Test fun statsAndStreak() {
        val s = Stats()
        var d = day
        repeat(3) {
            val q = lib.quoteFor(d, ZoneId.of("America/New_York"))
            s.record(Game(d, q, Mode.easy).guess(q.name, lib).first)
            d = d.adding(1)
        }
        assertEquals(3, s.liveStreak(d.adding(-1)))
        assertEquals(0, s.liveStreak(d.adding(2)))
    }

    @Test fun richText() {
        assertEquals("Tom & Jerry — “hi”", Rich.text("<b>Tom &amp; Jerry</b> &mdash; &ldquo;hi&rdquo;"))
        val runs = Rich.runs("a <a href=\"https://quotle.info/x\">link</a>")
        assertEquals("https://quotle.info/x", runs.first { it.text == "link" }.link)
    }
}
