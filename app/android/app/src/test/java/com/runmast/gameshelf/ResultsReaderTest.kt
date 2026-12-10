package com.runmast.gameshelf

import com.runmast.gameshelf.data.*
import com.runmast.gameshelf.services.Parser
import com.runmast.gameshelf.services.Reminders
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.Instant

/**
 * Game Shelf must read every game's results. The fixtures are the iPhone app's (app/ios/App/AppTests/Fixtures): each game's
 * file in its exact format. The Android games keep the same file (slate/android ShelfResults.kt), so one set of fixtures
 * checks both readers. The same cases as the iPhone app's ResultsReaderTests.swift.
 */
class ResultsReaderTest {
    private val folder = File(System.getProperty("shelf.fixtures")!!)
    private fun read(game: String) = ResultsReader.results(File(folder, "$game.json").readText(), game)
    private val dec9 = DayKey.of(2026, 12, 9)

    @Test fun readsEveryGamesFile() {
        val all = ResultsReader.results(folder)
        assertEquals(setOf("slate", "parity", "rungs", "quotle"), all.map { it.gameId }.toSet())
        assertEquals(setOf("slate", "parity", "rungs", "quotle"), ShelfHistory(all).gamesPlayed(dec9))
        assertTrue(all.all { it.fromApp })
    }

    @Test fun slate() {
        val r = read("slate")
        assertEquals("latest and history are the same game, counted once", 2, r.size)
        val today = r.first { it.day == dec9 }
        assertEquals(142, today.puzzleNumber); assertTrue(today.won); assertEquals(3, today.score); assertEquals("easy", today.mode)
        assertEquals("streak written as {current, max}", 2, today.reportedStreak)
        assertEquals("🪨", today.gameIcon)
        assertFalse("a loss reads as a loss", r[1].won)
    }

    @Test fun parityKeepsBothLevelsAndPlainNumberStreak() {
        val r = read("parity")
        val onDay = r.filter { it.day == dec9 }
        assertEquals(setOf("easy daily", "hard daily"), onDay.mapNotNull { it.mode }.toSet())
        assertEquals("Parity writes the streak as a plain number", 3, onDay.first { it.mode == "hard daily" }.reportedStreak)
        assertEquals("difficulty as a number reads as text", "9", onDay.first { it.mode == "hard daily" }.difficulty)
        assertNull(onDay.first().grid)
        val older = r.first { it.day == DayKey.of(2026, 12, 7) }
        assertNull(older.puzzleNumber); assertNull(older.reportedStreak)
        val s = GameStats(r, dec9)
        assertEquals(2, s.played); assertEquals("Dec 8 is missing, so the streak is 1", 1, s.current)
    }

    @Test fun rungsUsesTheLocalDateNotTheUtcPuzzleId() {
        val r = read("rungs")
        assertEquals(1, r.size)
        assertEquals(dec9, r[0].day)
        assertEquals(4, r[0].attempts); assertEquals(6, r[0].maxAttempts); assertNull(r[0].mode); assertEquals("medium", r[0].difficulty)
        assertEquals("🪜 4/6", r[0].summary)
    }

    @Test fun quotle() {
        val r = read("quotle")
        assertTrue(r.isNotEmpty())
        assertTrue(r.all { it.gameId == "quotle" })
    }

    @Test fun brokenFilesAreSkipped() {
        assertTrue(ResultsReader.results("not json", "x").isEmpty())
        assertTrue(ResultsReader.results("{\"history\": [{\"gameId\": \"x\"}]}", "x").isEmpty())
        assertEquals(1, ResultsReader.results("{\"latest\": {\"date\": \"2026-12-09\", \"result\": {\"won\": false}}}", "fallback")
            .single().let { assertEquals("fallback", it.gameId); assertFalse(it.won); 1 })
    }

    @Test fun androidGameFileReads() {
        // Slate for Android's own file: ShelfPayload with source "android-app".
        val text = """{"latest":{"gameId":"slate","gameName":"Slate","gameIcon":"🪨","gameUrl":"https://gameshelf.co/slate/","gameVersion":"1.0.0",
            "source":"android-app","timestamp":"2026-12-10T12:00:00Z","date":"2026-12-10","puzzleId":"2026-12-10","puzzleNumber":143,
            "result":{"won":true,"score":0,"hintsUsed":0,"gaveUp":false,"perfect":true},"streak":{"current":3,"max":5},
            "meta":{"mode":"easy","consonantCount":0,"wordsCompleted":8,"rating":"🟢"},"grid":"🟩","scoreLine":"0 consonants","shareText":"Slate #143"},
            "history":[]}"""
        val r = ResultsReader.results(text, "slate").single()
        assertEquals("android-app", r.source); assertTrue(r.fromApp); assertTrue(r.perfect); assertEquals("0 consonants", r.summary)
    }

    @Test fun pastedWinsLoseToTheGamesOwn() {
        val app = ShelfResult(gameId = "slate", day = dec9, won = true, source = "android-app", scoreLine = "app")
        val paste = app.copy(source = "paste", scoreLine = "paste")
        assertEquals("app", ShelfHistory(listOf(paste, app)).on(dec9).single().scoreLine)
    }

    @Test fun streaks() {
        val days = setOf(dec9, dec9.adding(-1), dec9.adding(-2), dec9.adding(-5))
        assertEquals(3, Streaks.current(days, dec9))
        assertEquals("today still open: yesterday's run counts", 3, Streaks.current(days, dec9.adding(1)))
        assertEquals(0, Streaks.current(days, dec9.adding(2)))
        assertEquals(3, Streaks.best(days))
    }

    @Test fun parserOutputBecomesResults() {
        val out = """[{"gameId":"wordle","puzzleNumber":1634,"score":"3/6","won":true,"grid":"⬛🟨⬛⬛🟩\n🟩🟩🟩🟩🟩","meta":{"perfect":false}},
            {"gameId":"connections","puzzleNumber":500,"score":"X/4","won":false,"grid":""}]"""
        val r = Parser.decode(out, "Wordle 1,634 3/6", dec9, Instant.parse("2026-12-09T20:00:00Z"))
        assertEquals(2, r.size)
        assertEquals(3, r[0].attempts); assertEquals(6, r[0].maxAttempts); assertEquals("paste", r[0].source); assertEquals(dec9, r[0].day)
        assertNull("a loss has no tries", r[1].attempts); assertNull(r[1].grid)
    }

    @Test fun bundledCatalogReads() {
        val games = CatalogSource.decode(File(System.getProperty("shelf.catalog")!!).readText())!!
        assertTrue(games.size > 20)
        assertTrue(games.any { it.id == "wordle" })
        assertEquals(games.size, games.map { it.id }.toSet().size)
    }

    @Test fun reminderText() {
        assertEquals("Rungs is still on today's shelf.", Reminders.message(listOf("Rungs"), 0))
        assertEquals("Rungs and Word Boxing are still on today's shelf. Your streak is 4 days.", Reminders.message(listOf("Rungs", "Word Boxing"), 4))
        assertEquals("3 games are still on today's shelf.", Reminders.message(listOf("a", "b", "c"), 1))
    }
}
