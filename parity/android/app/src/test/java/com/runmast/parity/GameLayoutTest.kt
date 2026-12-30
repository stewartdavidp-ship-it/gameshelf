package com.runmast.parity

import androidx.compose.ui.unit.dp
import com.runmast.parity.ui.GameLayout
import org.junit.Assert.*
import org.junit.Test

/** The tablet size rules (docs/tablet-pattern.md), the same as the iPhone app's GameLayoutTests. */
class GameLayoutTest {
    @Test fun aPhoneKeepsThePhoneLayout() {
        val l = GameLayout(411.dp, 860.dp)                    // Pixel 8, inside the system bars
        assertFalse(l.wide); assertFalse(l.sideBySide)
        assertEquals("as wide as the screen, less its padding", 379f, l.board.value, 0.01f)
        assertEquals(1f, l.textScale, 0f)
        assertEquals(10.dp, l.tileGap); assertEquals(26.dp, l.boardCorner)
    }

    @Test fun theWideLayoutStartsAt600() {
        assertFalse(GameLayout(599.5.dp, 1000.dp).wide)
        assertTrue(GameLayout(600.dp, 1000.dp).wide)
    }

    @Test fun splitScreenAtHalfATabletIsThePhoneLayout() = assertFalse(GameLayout(507.dp, 1208.dp).wide)

    @Test fun aTabletUprightGrowsToTheTopSizeInOneColumn() {
        val l = GameLayout(800.dp, 1208.dp)                   // Pixel Tablet, upright
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals("the board stops at 680dp", GameLayout.BOARD_MAX, l.board)
        assertEquals(GameLayout.BOARD_MAX, l.columnWidth)
    }

    @Test fun aTabletSidewaysPutsTheBoardBesideThePanel() {
        val l = GameLayout(1280.dp, 728.dp)                   // Pixel Tablet, sideways
        assertTrue(l.sideBySide)
        assertEquals("the height decides", 728f - GameLayout.SIDEWAYS_CHROME.value, l.board.value, 0.01f)
        assertTrue(l.columnWidth <= 1280.dp - GameLayout.SIDE * 2)
    }

    @Test fun aBigTabletStopsAtTheTopSize() {
        val l = GameLayout(1366.dp, 980.dp)
        assertEquals(GameLayout.BOARD_MAX, l.board)
        assertEquals(GameLayout.PANEL_MAX, l.panel)
    }

    @Test fun aSevenInchTabletUprightFits() {
        val l = GameLayout(600.dp, 936.dp)
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals(936f - GameLayout.UPRIGHT_CHROME.value, l.board.value, 0.01f)
        assertTrue(l.board <= l.columnWidth)
    }

    @Test fun aSmallWideWindowShrinksTheBoardNotThePanel() {
        val l = GameLayout(700.dp, 620.dp)
        assertTrue(l.sideBySide)
        assertEquals(GameLayout.PANEL_MIN, l.panel)
        assertEquals(700f - 2 * GameLayout.SIDE.value, l.columnWidth.value, 0.01f)
    }
}
