package com.runmast.wordboxing

import com.runmast.wordboxing.engine.Bot
import com.runmast.wordboxing.engine.Corner
import com.runmast.wordboxing.engine.Duel
import com.runmast.wordboxing.engine.Elo
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Phase
import com.runmast.wordboxing.engine.Rules
import com.runmast.wordboxing.engine.Words
import kotlinx.serialization.json.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import kotlin.random.Random

/**
 * The app must play by exactly the website's rules. parity-fixture.json was made by running wordboxing/index.html's own
 * functions (wordboxing/ios/tools/gen-fixture.mjs): every word's score, who swings first, Beginner's word check and Advanced
 * mode's plan check (the message and whether Submit is on, blocked words included), the free reveals and each guess's reveals, the Elo change and the rank names. The iPhone
 * app checks the same file (PuzzleParityTests.swift).
 */
class PuzzleParityTest {
    companion object {
        lateinit var f: JsonObject
        @BeforeClass @JvmStatic fun load() {
            TestWords.load()
            f = Json.parseToJsonElement(File(System.getProperty("wordboxing.fixture")!!).readText()).jsonObject
        }
    }

    private fun arr(k: String) = f[k]!!.jsonArray.map { it.jsonArray }
    private val JsonElement.s get() = jsonPrimitive.content
    private val JsonElement.i get() = jsonPrimitive.int
    private val JsonElement.b get() = jsonPrimitive.boolean
    private fun bits(b: BooleanArray) = b.joinToString("") { if (it) "1" else "0" }

    @Test fun wordListAndScoresMatchTheWebsite() {
        val scores = f["scores"]!!.jsonObject
        assertEquals("same word list", scores.keys, Words.shared.valid)
        val wrong = scores.filter { (w, s) -> Rules.score(w) != s.i }.keys
        assertEquals(emptySet<String>(), wrong)
        assertTrue(Words.shared.everyday.size > 400)
        assertTrue("every word the computer picks is a valid word", Words.shared.everyday.all(Words.shared::isWord))
    }

    @Test fun firstTurnMatchesTheWebsite() {
        val rows = arr("firstTurn")
        assertEquals(800, rows.size)
        val wrong = rows.filter { Rules.firstTurn(it[0].s, it[1].s).name != it[2].s }.map { "${it[0].s} v ${it[1].s}" }
        assertEquals(emptyList<String>(), wrong)
    }

    @Test fun pickCheckMatchesTheWebsite() {
        val rows = arr("picks")
        // The fixture's third value is the website's "Submit disabled", so it's the opposite of ok.
        val wrong = rows.map { Triple(it, Rules.checkPick(it[0].s), it[0].s) }
            .filter { (row, check) -> check.message != row[1].s || check.ok == row[2].b }
            .map { (row, check, w) -> "$w: ${check.message} / ${check.ok} vs ${row[1].s} / ${!row[2].b}" }
        assertEquals(emptyList<String>(), wrong)
        assertEquals("the website refuses exactly the app's blocked words",
            Words.shared.blocked, rows.filter { it[1].s.isNotEmpty() }.map { it[0].s }.toSet())
        assertTrue("the fixture has words that pass", rows.count { !it[2].b } > 60)
    }

    /** A blocked word (slurs and crude words) can never be anyone's secret word: not picked, not planned, not the computer's. */
    @Test fun blockedWordsAreNeverASecretWord() {
        val blocked = Words.shared.blocked
        assertTrue(blocked.size > 30)
        assertTrue("blocked words are still words, so a guess may be one", Words.shared.valid.containsAll(blocked))
        assertTrue("the computer never picks one", blocked.none { it in Words.shared.everydaySet })
        for (w in blocked.sorted()) {
            val d = Duel(Mode.beginner, "R", "B")
            assertFalse("picked $w", d.pick(Corner.red, w))
            assertFalse("picked $w in lower case", d.pick(Corner.red, w.lowercase()))
            assertEquals("", d.red.word)
            assertEquals(Rules.PickCheck("\"$w\" isn't allowed. Pick another word.", false), Rules.checkPick(w))
            val a = Duel(Mode.advanced, "R", "B")
            assertFalse("planned $w", a.plan(Corner.red, listOf(w, "QUICK", "FJORD")))
            assertFalse(Rules.checkPlan(listOf("QUICK", w, "FJORD")).ok)
        }
        val rng = Random(11)
        for (level in Bot.Level.entries) repeat(200) { assertFalse(Bot(level).pickWord(rng) in blocked) }
    }

    @Test fun planCheckMatchesTheWebsite() {
        var passing = 0
        val wrong = mutableListOf<String>()
        for (row in arr("plans")) {
            val words = row[0].jsonArray.map { it.s }
            val check = Rules.checkPlan(words)
            // The fixture's third value is the website's "Submit disabled", so it's the opposite of ok.
            if (check.message != row[1].s || check.ok == row[2].b) wrong += "$words: ${check.message} / ${check.ok} vs ${row[1].s} / ${!row[2].b}"
            if (check.ok) passing++
        }
        assertEquals(emptyList<String>(), wrong)
        assertTrue("the fixture has plans that pass", passing > 100)
    }

    @Test fun battleRevealsMatchTheWebsite() {
        val wrong = mutableListOf<String>()
        for (row in arr("battles")) {
            val mine = row[0].s; val theirs = row[1].s; val guesses = row[2].s; val steps = row[3].jsonArray
            val start = steps[0].jsonArray
            val mySight = Rules.freeReveals(mine, theirs)
            val theirSight = Rules.freeReveals(theirs, mine)
            if (bits(mySight) != start[0].s || bits(theirSight) != start[1].s) { wrong += "$mine/$theirs start"; continue }
            for ((n, g) in guesses.withIndex()) {
                Rules.reveal(g, theirs, mySight)
                if (bits(mySight) != steps[n + 1].s) { wrong += "$mine/$theirs guess $n $g"; break }
            }
        }
        assertEquals(emptyList<String>(), wrong)
    }

    /** The same battles through the Duel engine (both corners), so the engine and the rules agree. */
    @Test fun duelAgreesWithTheWebsite() {
        val wrong = mutableListOf<String>()
        for (row in arr("battles").take(150)) {
            val mine = row[0].s; val theirs = row[1].s; val guesses = row[2].s; val steps = row[3].jsonArray
            val d = Duel(Mode.beginner, "A", "B")
            d.pick(Corner.red, mine); d.pick(Corner.blue, theirs)
            if (d.phase != Phase.Fight) { wrong += "$mine/$theirs didn't start"; continue }
            if (bits(d.red.revealed) != steps[0].jsonArray[0].s || bits(d.blue.revealed) != steps[0].jsonArray[1].s) { wrong += "start $mine"; continue }
            for ((n, g) in guesses.withIndex()) {
                d.turn = Corner.red
                d.guess(Corner.red, g)
                if (bits(d.red.revealed) != steps[n + 1].s) { wrong += "$mine/$theirs $g"; break }
            }
        }
        assertEquals(emptyList<String>(), wrong)
    }

    @Test fun eloMatchesTheWebsite() {
        val wrong = arr("elo").filter { Elo.newRating(it[0].i, it[1].i, it[2].b, it[3].i) != it[4].i }.map { it.toString() }
        assertEquals(emptyList<String>(), wrong)
        for (row in arr("ranks")) assertEquals("rank at ${row[0].i}", row[1].s, Elo.rank(row[0].i).first)
    }
}
