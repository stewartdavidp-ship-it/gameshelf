package com.runmast.rungs

import androidx.compose.ui.unit.dp
import com.runmast.rungs.ui.GameLayout
import org.junit.Assert.*
import org.junit.Test
import kotlin.math.max
import kotlin.math.min

/** The tablet size rules (docs/tablet-pattern.md), the same as the iPhone app's GameLayoutTests. */
class GameLayoutTest {
    @Test fun aPhoneKeepsThePhoneLayout() {
        val l = GameLayout(411.dp, 860.dp)                    // Pixel 8, inside the system bars
        assertFalse(l.wide); assertFalse(l.sideBySide)
        assertEquals(52f, l.tile.value, 0.01f)
        assertEquals(411f - 32, l.wordsWidth.value, 0.01f)
        assertEquals(15f, l.wordFont, 0f); assertEquals(30f, l.pictureFont, 0f)
        assertEquals(52f, l.button.value, 0f); assertEquals(8f, l.tileGap.value, 0f); assertEquals(1f, l.textScale, 0f)
        // The old phone formula for the ladder.
        for (h in listOf(260f, 380f, 460f)) {
            val gap = max(10f, min(22f, h * 0.05f))
            val (rung, g) = l.rungs(h.dp)
            assertEquals(gap, g.value, 0.01f)
            assertEquals(max(46f, min(74f, (h - gap * 3 - 24) / 4)), rung.value, 0.01f)
        }
    }

    @Test fun splitScreenAtHalfATabletIsThePhoneLayout() {
        val l = GameLayout(507.dp, 1208.dp)
        assertFalse(l.wide)
        assertEquals("a tall narrow window doesn't stretch the rungs", GameLayout.PHONE_RUNG, l.rungs(1000.dp).first.value, 0.01f)
    }

    @Test fun aTabletUprightGrowsToATopSizeInOneColumn() {
        val l = GameLayout(800.dp, 1208.dp)                   // Pixel Tablet, upright
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals(GameLayout.TABLET_TILE, l.tile.value, 0.01f)
        assertEquals(GameLayout.COLUMN_MAX, l.columnWidth.value, 0.01f)
        assertEquals(GameLayout.TABLET_RUNG, l.rungs(900.dp).first.value, 0.01f)
        assertEquals(0.5f, l.ladderX, 0f)
    }

    @Test fun aSevenInchTabletKeepsItsLadderComfortable() {
        val l = GameLayout(600.dp, 912.dp)
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertTrue(l.tile.value > GameLayout.PHONE_TILE && l.tile.value < GameLayout.TABLET_TILE)
        assertEquals(600f - 64, l.columnWidth.value, 0.01f)
    }

    @Test fun aTabletSidewaysPutsTheLadderBesideTheWords() {
        val l = GameLayout(1280.dp, 728.dp)                   // Pixel Tablet, sideways
        assertTrue(l.sideBySide)
        assertEquals(GameLayout.PANE_MAX, l.wordsWidth.value, 0.01f)
        assertEquals("the sparks rise from the ladder", 0.25f, l.ladderX, 0f)
        val (rung, gap) = l.rungs(650.dp)
        assertTrue("the ladder fits the height", rung.value * 4 + gap.value * 3 + 24 <= 650.01f)
    }

    @Test fun aWideButShortWindowShrinksThePiecesToFit() {
        val l = GameLayout(912.dp, 552.dp)                    // a 7-inch tablet, sideways
        assertTrue(l.sideBySide)
        assertTrue(l.tile.value >= GameLayout.PHONE_TILE && l.tile.value < GameLayout.TABLET_TILE)
        val (rung, gap) = l.rungs(480.dp)
        assertTrue("the ladder fits the height", rung.value * 4 + gap.value * 3 + 24 <= 480.01f)
    }
}
