package com.runmast.quotle

import androidx.compose.ui.unit.dp
import com.runmast.quotle.ui.GameLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The tablet size rules (docs/tablet-pattern.md), the same as the iPhone and iPad app's GameLayoutTests. */
class GameLayoutTest {
    @Test fun aPhoneKeepsThePhoneLayout() {
        for ((w, h) in listOf(411 to 860, 360 to 592, 430 to 890)) {
            val l = GameLayout(w.dp, h.dp)
            assertFalse(l.wide); assertFalse(l.sideBySide)
            assertEquals("the phone's sizes, as before", 22f, l.quoteSize(12))
            assertEquals(19f, l.quoteSize(31))
            assertEquals(0.dp, l.topGap)
        }
    }

    @Test fun splitScreenAtHalfATabletIsThePhoneLayout() {
        assertFalse(GameLayout(507.dp, 1240.dp).wide)
        assertFalse("a short narrow window is still a phone's", GameLayout(507.dp, 400.dp).sideBySide)
    }

    @Test fun aTabletUprightIsOneColumnWithTheQuoteAtItsTopSize() {
        val l = GameLayout(800.dp, 1220.dp)
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals(720.dp, l.quoteWidth)
        assertEquals("the quote stops at 32", 32f, l.quoteSize(12))
        assertEquals(32 * 0.86f, l.quoteSize(31), 0.01f)
        assertEquals(120f, l.topGap.value, 0.01f)
    }

    @Test fun aTabletSidewaysPutsTheListBesideTheQuote() {
        val l = GameLayout(1280.dp, 740.dp)
        assertTrue(l.sideBySide)
        assertEquals(640.dp, l.quoteWidth)
        assertEquals(480.dp, l.peopleWidth)
        assertEquals(32f, l.quoteSize(12))
        assertEquals(0.dp, l.topGap)
    }

    @Test fun bothSidesFitEveryWideWindow() {
        for (w in 600..1400 step 20) {
            val l = GameLayout(w.dp, (w - 60).dp)
            assertTrue(l.sideBySide)
            assertTrue("$w across", l.quoteWidth.value + l.peopleWidth.value + GameLayout.GAP <= w - 2 * GameLayout.MARGIN + 0.01f)
            assertTrue("$w across: the quote has room", l.quoteWidth >= 230.dp)
            assertTrue("$w across: names have room", l.peopleWidth >= 280.dp)
            assertTrue(l.quoteSize(12) >= 20f)
        }
    }

    @Test fun aSmallTabletUpright() {
        val l = GameLayout(600.dp, 912.dp)    // 7-inch
        assertTrue(l.wide); assertFalse(l.sideBySide)
        assertEquals(552.dp, l.quoteWidth)
        assertEquals(27.6f, l.quoteSize(12), 0.01f)
    }
}
