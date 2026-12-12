package com.runmast.slate

import com.runmast.slate.data.ShelfPayload
import com.runmast.slate.engine.*
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.BeforeClass
import org.junit.Test
import java.io.File

/** The rules, on a made-up board. Each test is a rule from the website's game (slate/index.html), as in GameTests.swift. */
class GameTest {
    companion object {
        lateinit var lexicon: Lexicon
        @BeforeClass @JvmStatic fun load() {
            lexicon = File(System.getProperty("slate.words")!!).inputStream().use(Lexicon::load)
            Lexicon.shared = lexicon
        }
    }

    private val board = listOf("PLANT", "OCEAN", "STORM", "TRUCK", "PRINT", "BLOOM", "CRANE", "MINCE")
    private val today = DayKey.today()

    private fun type(g: Game, row: Int, word: String): Game.Verdict? {
        var full = false
        word.forEachIndexed { c, ch ->
            val k = g.cells[row][c].kind
            if (k == Cell.Kind.empty || k == Cell.Kind.guess) full = g.place(ch, Spot(row, c))
        }
        return if (full) g.check(row, lexicon) else null
    }

    @Test fun vowelsAreGivenAndConsonantsBlank() {
        val g = Game(today, Mode.easy, words = board)
        assertEquals(listOf(Cell.Kind.empty, Cell.Kind.empty, Cell.Kind.vowel, Cell.Kind.empty, Cell.Kind.empty), g.cells[0].map { it.kind })
        assertEquals("O", g.cells[1][0].letter)
    }

    @Test fun solvingAWordScoresTheCurrentCostAndFreesItsLetters() {
        val g = Game(today, Mode.easy, words = board)
        assertEquals(Game.Verdict.right, type(g, 0, "PLANT"))
        val freed = g.complete(0)
        assertEquals(0, g.score)
        assertEquals(0, g.rowScores[0])
        assertTrue(Spot(1, 4) in freed)
        assertEquals(Cell(Cell.Kind.fixed, "T"), g.cells[4][4])
        assertFalse(g.canPlace('P'))
    }

    @Test fun tappingYourLetterErasesIt() {
        val g = Game(today, Mode.easy, words = board)
        val blank = (0 until 5).map { Spot(0, it) }.first { g.cells[0][it.col].kind == Cell.Kind.empty }
        g.place('Q', blank)
        assertEquals(Cell.Kind.guess, g.cells[blank.row][blank.col].kind)
        assertTrue(g.erase(blank))
        assertEquals(Cell(Cell.Kind.empty, ""), g.cells[blank.row][blank.col])
        assertFalse("nothing left to erase", g.erase(blank))
        val vowel = (0 until 5).map { Spot(0, it) }.first { g.cells[0][it.col].kind == Cell.Kind.vowel }
        assertFalse("a given vowel can't be erased", g.erase(vowel))
        assertEquals("erasing is free", 0, g.consonantCount)
    }

    @Test fun hardModeFreesNothing() {
        val g = Game(today, Mode.hard, words = board)
        type(g, 0, "PLANT")
        assertEquals(emptyList<Spot>(), g.complete(0))
        assertEquals(Cell.Kind.empty, g.cells[1][4].kind)
        assertTrue(g.canPlace('P'))
    }

    @Test fun wrongRealWordCostsOneAndComesBackOut() {
        val g = Game(today, Mode.easy, words = board)
        assertEquals(Game.Verdict.wrong, type(g, 5, "GLOOM"))
        g.penalize(5)
        g.clearGuesses(5)
        assertEquals(1, g.consonantCount)
        assertEquals(1, g.penaltyCount)
        assertEquals(listOf(Cell.Kind.empty, Cell.Kind.empty, Cell.Kind.vowel, Cell.Kind.vowel, Cell.Kind.empty), g.cells[5].map { it.kind })
    }

    @Test fun madeUpWordIsFree() {
        val g = Game(today, Mode.easy, words = board)
        assertEquals(Game.Verdict.notAWord, type(g, 6, "BRANE"))
        g.clearGuesses(6)
        assertEquals(0, g.consonantCount)
    }

    @Test fun revealShowsALetterEverywhereForOne() {
        val g = Game(today, Mode.easy, words = board)
        val filled = g.reveal('T')
        assertEquals(1, g.consonantCount)
        assertEquals(4, filled?.size)   // planT, sTorm, Truck, prinT
        assertNull("a letter can only be shown once", g.reveal('T'))
        assertNull("vowels are never revealed", g.reveal('A'))
    }

    @Test fun interchangeableRowsSwap() {
        val words = listOf("PLANT", "GRANT", "STORM", "TRUCK", "PRINT", "BLOOM", "TRICK", "OCEAN")
        val g = Game(today, Mode.hard, words = words)
        assertEquals(Game.Verdict.right, type(g, 0, "GRANT"))
        assertEquals("GRANT", g.words[0])
        assertEquals("PLANT", g.words[1])
    }

    @Test fun theFiftyPointLimit() {
        val g = Game(today, Mode.hard, words = board)
        for (l in "BCDFGHJ") g.reveal(l)
        assertTrue(g.over)
        assertFalse(g.won)
        assertTrue(g.cells.flatten().all { it.kind == Cell.Kind.failed || it.kind == Cell.Kind.vowel || it.kind == Cell.Kind.fixed })
    }

    @Test fun winningAllEight() {
        val g = Game(today, Mode.hard, words = board)
        board.forEachIndexed { r, w -> assertEquals(Game.Verdict.right, type(g, r, w)); g.complete(r) }
        assertTrue(g.over)
        assertTrue(g.won)
        assertEquals(0, g.score)
        assertEquals("Perfect", g.rating?.key)
        val share = g.shareText(3)
        assertTrue(share.startsWith("🪨 Slate #"))
        assertTrue(share.contains("🔴 Hard · 🔥3"))
        assertTrue(share.endsWith("\nTry it: https://gameshelf.co/slate/"))
    }

    @Test fun freedLetterFillsASquareAWrongGuessHeld() {
        val g = Game(today, Mode.easy, words = board)
        g.place('D', Spot(4, 4))
        type(g, 0, "PLANT"); g.complete(0)
        assertEquals("a freed letter doesn't overwrite a guess", Cell(Cell.Kind.guess, "D"), g.cells[4][4])
        g.clearGuesses(4)
        assertEquals(Cell(Cell.Kind.fixed, "T"), g.cells[4][4])
    }

    @Test fun streaks() {
        val stats = Stats()
        val g1 = Game(DayKey(2026, 12, 7), Mode.hard, words = board)
        board.forEachIndexed { r, w -> type(g1, r, w); g1.complete(r) }
        stats.record(g1)
        val g2 = Game(DayKey(2026, 12, 8), Mode.hard, words = board)
        board.forEachIndexed { r, w -> type(g2, r, w); g2.complete(r) }
        stats.record(g2)
        stats.record(g2)   // the same day again doesn't count
        assertEquals(2, stats.gamesPlayed)
        assertEquals(2, stats.currentStreak)
        assertEquals(2, stats.liveStreak(DayKey(2026, 12, 9)))
        assertEquals(0, stats.liveStreak(DayKey(2026, 12, 11)))
    }

    @Test fun ratings() {
        assertEquals("Perfect", Rating.of(0, Mode.easy).key)
        assertEquals("Expert", Rating.of(5, Mode.easy).key)
        assertEquals("Skilled", Rating.of(6, Mode.easy).key)
        assertEquals("Master", Rating.of(8, Mode.hard).key)
        assertEquals("Completed", Rating.of(49, Mode.hard).key)
    }

    @Test fun savedGameComesBackTheSame() {
        val g = Game(today, Mode.easy, words = board)
        type(g, 0, "PLANT"); g.complete(0); g.reveal('S'); g.place('B', Spot(5, 0))
        val back = Json.decodeFromString<Game>(Json.encodeToString(g))
        assertEquals(Json.encodeToString(g), Json.encodeToString(back))
        assertEquals(g.cells, back.cells)
        assertEquals(g.consonantCount, back.consonantCount)
    }

    @Test fun gameShelfPayloadMatchesTheWebsiteShape() {
        val g = Game(DayKey(2026, 12, 9), Mode.easy, words = board)
        board.forEachIndexed { r, w -> if (!g.isSolved(r) && type(g, r, w) == Game.Verdict.right) g.complete(r) }
        val json = Json.parseToJsonElement(Json.encodeToString(ShelfPayload.of(g, Stats(), "1.0.0"))).jsonObject
        for (key in listOf("gameId", "gameName", "puzzleId", "puzzleNumber", "result", "streak", "meta", "grid", "scoreLine", "shareText", "source")) {
            assertNotNull(key, json[key])
        }
        assertEquals("slate", json["gameId"]!!.jsonPrimitive.content)
        assertEquals("2026-12-09", json["puzzleId"]!!.jsonPrimitive.content)
        assertEquals(335, json["puzzleNumber"]!!.jsonPrimitive.int)
        assertEquals("android-app", json["source"]!!.jsonPrimitive.content)
    }
}
