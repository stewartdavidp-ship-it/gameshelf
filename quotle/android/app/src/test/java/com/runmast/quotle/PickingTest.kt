package com.runmast.quotle

import com.runmast.quotle.engine.DataFile
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Library
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.ui.Picking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.ZoneId

/** Picking someone by typing, Return and the arrows, the same as the iPhone and iPad app's PickTests. */
class PickingTest {
    private val lib = Library.of(File(System.getProperty("quotle.data")!!).inputStream().use(DataFile::load))
    private val day = DayKey(2026, 3, 1)
    private var game = Game(day, lib.quoteFor(day, ZoneId.of("America/New_York")), Mode.easy)
    private val pick = Picking({ game }, { lib })

    @Test fun returnPicksTheFirstMatchThenGuesses() {
        pick.query = "twain"
        assertEquals(Picking.Return.Picked, pick.keyReturn())
        assertEquals("Mark Twain", pick.chosen)
        assertEquals(Picking.Return.Guess("Mark Twain"), pick.keyReturn())
    }

    @Test fun returnWithNothingTypedOrNoMatchDoesNothing() {
        assertEquals(Picking.Return.Nothing, pick.keyReturn())
        pick.query = "zzzz"
        assertEquals(Picking.Return.Nothing, pick.keyReturn())
        assertNull(pick.chosen)
    }

    @Test fun typingAfterAPickMakesReturnPickAgain() {
        pick.toggle("Oscar Wilde")
        pick.query = "twain"
        assertEquals("never guesses someone who isn't what was typed", Picking.Return.Picked, pick.keyReturn())
        assertEquals("Mark Twain", pick.chosen)
    }

    @Test fun theArrowsMoveThePickPastGuessedPeopleAndStopAtTheEnds() {
        val names = pick.listed().flatMap { it.names }
        pick.keyMove(1); assertEquals(names[0], pick.chosen)
        pick.keyMove(-1); assertEquals("stops at the top", names[0], pick.chosen)
        pick.keyMove(1); pick.keyMove(1); assertEquals(names[2], pick.chosen)
        pick.clear()
        pick.keyMove(-1); assertEquals("up from nothing starts at the end", names.last(), pick.chosen)

        // Hard mode keeps a guessed person in the list; the arrows skip them.
        game = Game(day, game.quote, Mode.hard)
        val hard = pick.listed().flatMap { it.names }
        game = game.guess(hard[0], lib).first
        pick.clear()
        pick.keyMove(1); assertEquals(hard[1], pick.chosen)
    }

    @Test fun theListIsInEraOrderAndHasEveryoneOnce() {
        val listed = pick.listed()
        assertEquals(Eras.all.filter { e -> listed.any { it.id == e } }, listed.map { it.id })
        assertEquals(game.candidates(lib).sorted(), listed.flatMap { it.names }.sorted())
    }

    @Test fun tappingAgainUnpicksAndClearStartsFresh() {
        pick.toggle("Oscar Wilde"); pick.toggle("Oscar Wilde")
        assertNull(pick.chosen)
        pick.query = "wil"; pick.toggle("Oscar Wilde")
        assertTrue(pick.started)
        pick.clear()
        assertNull(pick.chosen); assertEquals("", pick.query)
    }

    @Test fun aClueThatTakesThePickOutOfTheListForgetsIt() {
        pick.toggle("Mark Twain")
        game = game.useNarrow(lib)!!
        val inFive = "Mark Twain" in game.candidates(lib)
        pick.refresh()
        assertEquals(if (inFive) "Mark Twain" else null, pick.chosen)
        pick.clear(); pick.toggle(game.quote.name); pick.refresh()
        assertEquals("someone still in the list stays picked", game.quote.name, pick.chosen)
    }
}
