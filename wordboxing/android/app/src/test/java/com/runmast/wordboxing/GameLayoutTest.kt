package com.runmast.wordboxing

import androidx.compose.ui.unit.dp
import com.runmast.wordboxing.ui.GameLayout
import org.junit.Assert.*
import org.junit.Test

/** The tablet size rules (docs/tablet-pattern.md), the same as the iPhone app's GameLayoutTests. */
class GameLayoutTest {
    @Test fun aPhoneKeepsThePhoneLayout() {
        val l = GameLayout(393.dp, 780.dp)
        assertFalse(l.wide); assertFalse(l.sideBySide)
        assertEquals(listOf(58.dp, 42.dp, 56.dp, 42.dp), listOf(l.theirTile, l.myTile, l.pickTile, l.planTile))
        assertEquals("the old phone formula", (393f - 12 - 45 - 8) / 10, l.key.value, 0.01f)
        assertEquals(48.dp, l.keyHeight); assertEquals(1f, l.textScale)
        assertEquals("keys stop at 38dp on a big phone", 38.dp, GameLayout(480.dp, 900.dp).key)
    }

    @Test fun splitScreenAtHalfATabletIsThePhoneLayout() = assertFalse(GameLayout(507.dp, 1208.dp).wide)

    @Test fun aTabletUprightGrowsToATopSizeInOneColumn() {
        val l = GameLayout(800.dp, 1232.dp)                   // Pixel Tablet, upright
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals(GameLayout.TABLET_TILE, l.theirTile)
        assertEquals(GameLayout.TABLET_KEY, l.key)
        assertEquals(GameLayout.COLUMN_MAX, l.pane)
    }

    @Test fun aTabletSidewaysPutsTheWordsBesideTheKeyboard() {
        for (l in listOf(GameLayout(1280.dp, 752.dp), GameLayout(960.dp, 552.dp))) {   // Pixel Tablet, and a 7-inch
            assertTrue(l.sideBySide)
            assertFits(l)
        }
    }

    @Test fun aShortWindowShrinksTheTilesToFit() {
        val l = GameLayout(1180.dp, 460.dp)
        assertTrue(l.sideBySide)
        assertTrue(l.theirTile < GameLayout.TABLET_TILE)
        assertTrue(l.keyHeight < 64.dp)
        assertFits(l)
    }

    @Test fun aSevenInchTabletUprightFits() {
        val l = GameLayout(600.dp, 912.dp)
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertFits(l)
    }

    /** The words, the plan rows and the ten keys all fit across their half (or column). */
    private fun assertFits(l: GameLayout) {
        assertTrue("their word", l.theirTile.value * GameLayout.WORD_WIDE <= l.pane.value + 0.01f)
        assertTrue("the word you pick", l.pickTile.value * GameLayout.WORD_WIDE <= l.pane.value + 0.01f)
        assertTrue("a plan row", l.planTile.value * GameLayout.WORD_WIDE + 56 <= l.pane.value + 0.01f)
        assertTrue("ten keys", l.key.value * 10 + l.keyGap.value * 9 <= l.pane.value + 0.01f)
    }
}
