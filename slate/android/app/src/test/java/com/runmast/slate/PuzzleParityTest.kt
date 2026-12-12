package com.runmast.slate

import com.runmast.slate.engine.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/**
 * The app must give the same puzzle as gameshelf.co/slate on every day. parity-fixture.json was made by running the
 * website's own functions (slate/ios/tools/gen-words.mjs); this compares every day from launch to the end of 2029.
 * The iPhone app runs the same fixture (PuzzleParityTests.swift).
 */
class PuzzleParityTest {
    private val lexicon = File(System.getProperty("slate.words")!!).inputStream().use(Lexicon::load)

    @Test fun everyDayMatchesTheWebsite() {
        val days = Json.parseToJsonElement(File(System.getProperty("slate.fixture")!!).readText()).jsonObject["days"]!!.jsonArray
        assertTrue(days.size > 1400)
        val mismatches = mutableListOf<String>()
        for (d in days) {
            val day = d.jsonArray
            val key = DayKey.parse(day[0].jsonPrimitive.content)!!
            val words = Puzzle.words(key, lexicon)
            if (words.joinToString("") != day[1].jsonPrimitive.content) mismatches += "$key words $words vs ${day[1]}"
            val easy = Difficulty.analyze(words, Mode.easy, lexicon)
            val hard = Difficulty.analyze(words, Mode.hard, lexicon)
            if (easy.stars != day[2].jsonPrimitive.int || easy.score != day[3].jsonPrimitive.int) mismatches += "$key easy $easy vs ${day[2]} ${day[3]}"
            if (hard.stars != day[4].jsonPrimitive.int || hard.score != day[5].jsonPrimitive.int) mismatches += "$key hard $hard vs ${day[4]} ${day[5]}"
        }
        assertTrue("${mismatches.size} days differ from the website, first: ${mismatches.take(5)}", mismatches.isEmpty())
    }

    @Test fun puzzleNumbers() {
        assertEquals(1, Puzzle.number(DayKey(2026, 1, 9)))
        assertEquals(335, Puzzle.number(DayKey(2026, 12, 9)))
        // Across a daylight-saving change (March 8, 2026 in the US).
        assertEquals(2, Puzzle.number(DayKey(2026, 3, 9)) - Puzzle.number(DayKey(2026, 3, 7)))
    }
}
