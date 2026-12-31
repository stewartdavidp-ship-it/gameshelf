package com.runmast.gameshelf

import com.runmast.gameshelf.data.DayKey
import com.runmast.gameshelf.ui.HubKey
import com.runmast.gameshelf.ui.HubNav
import com.runmast.gameshelf.ui.HubPage
import com.runmast.gameshelf.ui.Tab
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** What the arrow keys, Enter and Escape do in a list (HubNav.kt), as in the iPhone app's HubNavTests.swift. */
class HubNavTest {
    private val games = listOf("slate", "parity", "rungs").map { HubPage.Game(it) }
    private val today = DayKey.of(2026, 12, 9)

    private fun press(nav: HubNav, vararg keys: HubKey, twoPanes: Boolean): String? {
        var open: String? = null
        for (k in keys) open = nav.press(k, games, games.first(), twoPanes, today)
        return open
    }

    @Test fun twoPanesArrowsChangeTheGameAndEnterOpensIt() {
        val nav = HubNav()
        assertEquals("the first game is chosen to begin with", "slate", press(nav, HubKey.Enter, twoPanes = true))
        assertNull(press(nav, HubKey.Down, twoPanes = true))
        assertEquals(HubPage.Game("parity"), nav.picks[Tab.Today])
        press(nav, HubKey.Down, HubKey.Down, HubKey.Down, twoPanes = true)
        assertEquals("and it stops at the end", HubPage.Game("rungs"), nav.picks[Tab.Today])
        assertEquals("rungs", press(nav, HubKey.Enter, twoPanes = true))
        press(nav, HubKey.Up, HubKey.Up, HubKey.Up, twoPanes = true)
        assertEquals(HubPage.Game("slate"), nav.picks[Tab.Today])
        assertEquals("only moves that went somewhere scroll the list", 4, nav.keyMoves)
    }

    @Test fun onePaneArrowsMarkEnterShowsThePageThenOpensAndEscapeGoesBack() {
        val nav = HubNav()
        assertNull(press(nav, HubKey.Down, HubKey.Down, twoPanes = false))
        assertNull("moving opens nothing", nav.picks[Tab.Today])
        assertEquals(HubPage.Game("parity"), nav.marked(null, twoPanes = false))
        assertNull(press(nav, HubKey.Enter, twoPanes = false))
        assertEquals("Enter shows its page", HubPage.Game("parity"), nav.picks[Tab.Today])
        assertEquals("Enter again opens the game", "parity", press(nav, HubKey.Enter, twoPanes = false))
        press(nav, HubKey.Down, HubKey.Escape, twoPanes = false)
        assertNull("Escape goes back", nav.picks[Tab.Today])
        assertEquals("to the same place in the list", HubPage.Game("parity"), nav.marked(null, twoPanes = false))
    }

    @Test fun aChoiceOutlivesATurnAndANarrowWindow() {
        val nav = HubNav()
        nav.choose(HubPage.Game("rungs"))
        nav.tab = Tab.History
        nav.tab = Tab.Today
        assertEquals(HubPage.Game("rungs"), nav.marked(HubPage.Game("slate"), twoPanes = true))
        assertEquals(HubPage.Game("rungs"), nav.picks[Tab.Today])
    }

    @Test fun historyWalksTheCalendarThenTheGames() {
        fun step(from: HubPage?, key: HubKey) = HubNav.step(from, key, games, true, today)
        fun day(month: Int, day: Int) = HubPage.Day(DayKey.of(2026, month, day))
        val now = HubPage.Day(today)
        assertEquals(day(12, 8), step(now, HubKey.Left))
        assertEquals("not past today", now, step(now, HubKey.Right))
        assertEquals(day(12, 2), step(now, HubKey.Up))
        assertEquals(day(11, 30), step(day(12, 1), HubKey.Left))
        assertEquals(now, step(day(12, 2), HubKey.Down))
        assertEquals("below the calendar are the games", HubPage.Game("slate"), step(now, HubKey.Down))
        assertEquals("and back up", now, step(HubPage.Game("slate"), HubKey.Up))
        assertEquals(HubPage.Game("rungs"), step(HubPage.Game("rungs"), HubKey.Down))
    }

    @Test fun anEmptyListTakesKeysQuietly() {
        val nav = HubNav()
        for (k in HubKey.entries) for (two in listOf(true, false)) assertNull(nav.press(k, emptyList(), null, two, today))
        assertNull(nav.picks[Tab.Today])
    }
}
