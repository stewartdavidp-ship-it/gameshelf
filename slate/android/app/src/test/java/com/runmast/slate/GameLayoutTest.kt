package com.runmast.slate

import androidx.compose.ui.unit.dp
import com.runmast.slate.ui.GameLayout
import org.junit.Assert.*
import org.junit.Test
import kotlin.math.min

/** The tablet size rules (docs/tablet-pattern.md), the same as the iPhone app's GameLayoutTests. */
class GameLayoutTest {
    @Test fun aPhoneKeepsThePhoneLayout() {
        val l = GameLayout(411.dp, 860.dp)                    // Pixel 8, inside the system bars
        assertFalse(l.wide); assertFalse(l.sideBySide)
        assertEquals(min(58f, min((411f - 48) / 5.9f - 6, (860f - 360) / 8.9f)), l.tile.value, 0.01f)
        assertEquals(min(52f, (411f - 32 - 36) / 7), l.key.value, 0.01f)
    }

    @Test fun splitScreenAtHalfATabletIsThePhoneLayout() = assertFalse(GameLayout(507.dp, 1208.dp).wide)

    @Test fun aTabletUprightGrowsToATopSizeInOneColumn() {
        val l = GameLayout(800.dp, 1208.dp)                   // Pixel Tablet, upright
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertTrue(l.tile.value <= GameLayout.TABLET_TILE)
        assertTrue(l.tile.value > GameLayout.PHONE_TILE)
        assertEquals(GameLayout.TABLET_KEY, l.key.value, 0.01f)
        assertEquals(GameLayout.COLUMN_MAX, l.columnWidth.value, 0.01f)
    }

    @Test fun aTabletSidewaysPutsTheBoardBesideTheKeyboard() {
        val l = GameLayout(1280.dp, 728.dp)                   // Pixel Tablet, sideways
        assertTrue(l.sideBySide)
        assertTrue(l.tile.value * GameLayout.BOARD_TALL <= 728f - 96 + 0.01f)
    }

    @Test fun aBigTabletStopsAtTheTopSize() {
        val l = GameLayout(1366.dp, 980.dp)
        assertEquals(GameLayout.TABLET_TILE, l.tile.value, 0.01f)
        assertEquals(GameLayout.TABLET_KEY, l.key.value, 0.01f)
    }
}
