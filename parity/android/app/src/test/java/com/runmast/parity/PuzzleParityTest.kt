package com.runmast.parity

import com.runmast.parity.engine.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/**
 * The app must give the same board as gameshelf.co/parity on every day. parity-fixture.json was made by running the website's
 * own code (parity/ios/tools/gen-fixture.mjs): its distance tables, its daily board for Easy and Hard, and the move its Hint
 * button shows, for every day from launch to the end of 2029. The iPhone app runs the same fixture (PuzzleParityTests.swift).
 */
class PuzzleParityTest {
    private val fixture = Json.parseToJsonElement(File(System.getProperty("parity.fixture")!!).readText()).jsonObject

    @Test fun tablesMatchTheWebsite() {
        val tables = fixture["tables"]!!.jsonObject
        for (rules in Rules.entries) {
            val t = Tables.get(rules)
            val want = tables[rules.name]!!.jsonObject
            assertEquals("$rules longest board", want["maxd"]!!.jsonPrimitive.int, t.maxDist)
            assertEquals("$rules boards that can get home", want["reached"]!!.jsonPrimitive.int, t.byDist.size)
            assertEquals("$rules boards at each distance", want["counts"]!!.jsonArray.map { it.jsonPrimitive.int }, (0..t.maxDist).map(t::count))
        }
        val wrong = mutableListOf<String>()
        for (row in fixture["sample"]!!.jsonArray) {
            val r = row.jsonArray.map { it.jsonPrimitive.int }
            if (Tables.get(Rules.easy).dist[r[0]].toInt() != r[1]) wrong += "easy rank ${r[0]}"
            if (Tables.get(Rules.hard).dist[r[0]].toInt() != r[2]) wrong += "hard rank ${r[0]}"
        }
        assertTrue("${wrong.size} sample boards differ: ${wrong.take(5)}", wrong.isEmpty())
    }

    @Test fun everyDayMatchesTheWebsite() {
        val days = fixture["days"]!!.jsonArray
        assertTrue(days.size > 1100)
        val wrong = mutableListOf<String>()
        for (d in days) {
            val row = d.jsonArray
            val day = DayKey.parse(row[0].jsonPrimitive.content)!!
            if (Daily.number(day) != row[1].jsonPrimitive.int) wrong += "$day number ${Daily.number(day)} vs ${row[1]}"
            for ((rules, col) in listOf(Rules.easy to 2, Rules.hard to 5)) {
                val t = Tables.get(rules)
                val deal = Daily.deal(day, rules, t)
                val board = deal.board.joinToString("")
                if (board != row[col].jsonPrimitive.content || deal.par != row[col + 1].jsonPrimitive.int)
                    wrong += "$day $rules $board/${deal.par} vs ${row[col]}/${row[col + 1]}"
                val hint = t.bestMove(deal.board)?.let { "${it.a}-${it.b}" } ?: ""
                if (hint != row[col + 2].jsonPrimitive.content) wrong += "$day $rules hint $hint vs ${row[col + 2]}"
            }
        }
        assertTrue("${wrong.size} differences from the website, first: ${wrong.take(5)}", wrong.isEmpty())
    }

    /** Proves the test above can fail: a daily board seeded with the wrong key is a different board. */
    @Test fun parityCheckHasTeeth() {
        val row = fixture["days"]!!.jsonArray[100].jsonArray
        val day = DayKey.parse(row[0].jsonPrimitive.content)!!
        val other = Daily.deal(day.adding(7), Rules.easy, Tables.get(Rules.easy))
        assertNotEquals(row[2].jsonPrimitive.content, other.board.joinToString(""))
    }

    @Test fun puzzleNumbers() {
        assertEquals(1, Daily.number(DayKey(2026, 9, 22)))
        assertEquals(79, Daily.number(DayKey(2026, 12, 9)))
        // Across a daylight-saving change (November 1, 2026 in the US).
        assertEquals(2, Daily.number(DayKey(2026, 11, 2)) - Daily.number(DayKey(2026, 10, 31)))
    }
}
