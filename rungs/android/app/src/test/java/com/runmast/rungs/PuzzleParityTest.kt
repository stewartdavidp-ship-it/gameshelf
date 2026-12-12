package com.runmast.rungs

import com.runmast.rungs.engine.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import com.runmast.rungs.services.PuzzleUpdates
import java.time.ZoneId

/**
 * The app must give the same puzzle as gameshelf.co/rungs on every day, in every time zone. parity-fixture.json was made by
 * running the website's own functions with the clock set to each day (rungs/tools/gen-puzzles.mjs). This compares every
 * day from 2026-01-10 to the end of 2029 in five zones: the puzzle number, which puzzle, the order the tiles are dealt, the
 * order of the ladder question's choices, and the tutorial's deal. The iPhone app runs the same fixture.
 */
class PuzzleParityTest {
    private val book = File(System.getProperty("rungs.puzzles")!!).inputStream().use(PuzzleBook::load)
    private val zones = Json.parseToJsonElement(File(System.getProperty("rungs.fixture")!!).readText()).jsonObject["zones"]!!.jsonObject

    @Test fun everyDayMatchesTheWebsiteInEveryZone() {
        assertEquals(5, zones.size)
        var checked = 0
        val mismatches = mutableListOf<String>()
        for ((zoneName, days) in zones.entries.sortedBy { it.key }) {
            val zone = ZoneId.of(zoneName)
            assertTrue(zoneName, days.jsonArray.size > 1400)
            for (row in days.jsonArray) {
                val r = row.jsonArray
                val day = DayKey.parse(r[0].jsonPrimitive.content)!!
                val number = Schedule.number(day, book, zone)
                val index = Schedule.index(day, book, zone)
                val game = Game.daily(day, book = book, zone = zone)
                val tiles = game.dealt.joinToString("")
                val choices = game.choiceOrder.joinToString("")
                val tutorial = Game.tutorial(day, book).dealt.joinToString("")
                if (number != r[1].jsonPrimitive.int) mismatches += "$zoneName $day number $number vs ${r[1]}"
                if (index != r[2].jsonPrimitive.int) mismatches += "$zoneName $day puzzle $index vs ${r[2]}"
                if (tiles != r[3].jsonPrimitive.content) mismatches += "$zoneName $day tiles $tiles vs ${r[3]}"
                if (choices != r[4].jsonPrimitive.content) mismatches += "$zoneName $day choices $choices vs ${r[4]}"
                if (tutorial != r[5].jsonPrimitive.content) mismatches += "$zoneName $day tutorial $tutorial vs ${r[5]}"
                checked += 5
            }
        }
        assertTrue("${mismatches.size} of $checked checks differ from the website, first: ${mismatches.take(5)}", mismatches.isEmpty())
    }

    /** Proves the test can fail: a schedule one day off differs from the website on most days. */
    @Test fun anOffByOneScheduleWouldFail() {
        val zone = ZoneId.of("America/New_York")
        val wrong = zones["America/New_York"]!!.jsonArray.count { row ->
            val r = row.jsonArray
            Schedule.index(DayKey.parse(r[0].jsonPrimitive.content)!!.adding(1), book, zone) != r[2].jsonPrimitive.int
        }
        assertTrue(wrong > 1000)
    }

    @Test fun knownDays() {
        val ny = ZoneId.of("America/New_York"); val london = ZoneId.of("Europe/London")
        val dec9 = DayKey(2026, 12, 9)
        assertEquals(330, Schedule.number(dec9, book, ny))
        assertEquals(329, Schedule.number(dec9, book, london))
        // The website repeats a number the day after the clocks spring forward and skips one after they fall back.
        assertEquals(Schedule.number(DayKey(2026, 3, 8), book, ny), Schedule.number(DayKey(2026, 3, 9), book, ny))
        assertEquals(2, Schedule.number(DayKey(2026, 11, 2), book, ny) - Schedule.number(DayKey(2026, 11, 1), book, ny))
    }

    /** JavaScript's shuffle passes 2^53 in its products; a version using exact integer arithmetic would drift. */
    @Test fun shuffleMatchesJavaScriptDoubles() {
        var exact = 20261209L
        val a = (1..8).toMutableList()
        var i = 7
        while (i > 0) {
            exact = (exact * 1103515245L + 12345L) and 0x7fffffffL
            val j = (exact.toDouble() / 0x7fffffff.toDouble() * (i + 1)).toInt()
            val t = a[i]; a[i] = a[j]; a[j] = t; i -= 1
        }
        assertNotEquals("integer arithmetic should differ from the browser's", a, Schedule.shuffle((1..8).toList(), 20261209))
    }

    /**
     * Adding puzzles never moves a day already played: a book grown by six puzzles and a new schedule part plays exactly the
     * website's puzzle on every day before the part starts, then the new puzzles in order.
     */
    @Test fun addingPuzzlesLeavesEarlierDaysAlone() {
        val n = book.puzzles.size
        val last = book.schedule.last()
        val from = last.from + 30
        val grown = book.copy(schedule = book.schedule + PuzzleBook.Part(from, last.count, n + 6), puzzles = book.puzzles + book.puzzles.take(6))
        assertTrue(grown.isUsable)
        val ny = ZoneId.of("America/New_York")
        var before = 0
        for (row in zones["America/New_York"]!!.jsonArray) {
            val r = row.jsonArray
            if (r[1].jsonPrimitive.int >= from) continue
            val day = DayKey.parse(r[0].jsonPrimitive.content)!!
            assertEquals("$day", r[2].jsonPrimitive.int, Schedule.index(day, grown, ny))
            assertEquals("$day", r[3].jsonPrimitive.content, Game.daily(day, book = grown, zone = ny).dealt.joinToString(""))
            before++
        }
        assertTrue(before > 250)
        assertEquals(listOf(n, n + 1, n + 2, n + 3, n + 4, n + 5, 0, 1), (0 until 8).map { Schedule.index(from + it, grown) })
    }

    /** A download is used only when it's whole and at least as far along as the book in use. */
    @Test fun downloadRules() {
        val text = File(System.getProperty("rungs.puzzles")!!).readText()
        assertEquals(book, PuzzleBook.decode(text))
        assertNull(PuzzleBook.decode("<html>Not found</html>"))
        val tooLong = book.copy(schedule = listOf(PuzzleBook.Part(271, 0, book.puzzles.size + 1)))
        assertNull("a part can't go round puzzles that aren't there",
            PuzzleBook.decode(PuzzleBook.json.encodeToString(PuzzleBook.serializer(), tooLong)))
        val shorter = book.copy(schedule = listOf(PuzzleBook.Part(271, 0, 10)), puzzles = book.puzzles.take(10))
        assertFalse(PuzzleUpdates.supersedes(shorter, book))
        assertTrue(PuzzleUpdates.supersedes(book, shorter))
        assertTrue(PuzzleUpdates.supersedes(book, book))
    }

    /** The website's own puzzle file, rungs/puzzles.json, which the build packs into the app. */
    @Test fun everyPuzzleIsWellFormed() {
        assertTrue(book.puzzles.size >= 54)
        for ((i, p) in (book.puzzles + book.tutorial).withIndex()) {
            assertEquals("puzzle $i", 8, p.items.size)
            assertEquals("puzzle $i pairs use every word once", p.items.map { it.id }.toSet(), p.pairs.flatten().toSet())
            assertEquals("puzzle $i", setOf(0, 1, 2, 3), p.order.toSet())
            assertEquals("puzzle $i", 3, p.decoys.size)
            assertTrue("puzzle $i kind ${p.kind}", Kind.entries.any { it.name == (p.kind ?: "word") })
            for (pi in 0 until 4) {
                val runs = p.phrase(pi, lit = true)
                assertEquals("puzzle $i pair $pi", 2, runs.size)
                assertTrue("puzzle $i pair $pi lights its step", runs.flatten().any { it.lit } || p.keys[pi] == null)
            }
        }
    }
}
