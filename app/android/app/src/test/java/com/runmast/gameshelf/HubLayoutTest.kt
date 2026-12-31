package com.runmast.gameshelf

import androidx.compose.ui.unit.dp
import com.runmast.gameshelf.ui.HubLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The layout chosen from a width (HubLayout.kt): the same numbers as the iPhone app's HubLayoutTests.swift, less the rail. */
class HubLayoutTest {
    @Test fun phonesAndHalfWindowsKeepThePhoneLayout() {
        for (w in listOf(320, 360, 393, 411, 448, 507, 599)) {
            val l = HubLayout(w.dp)
            assertFalse("$w", l.wide); assertFalse("$w", l.twoPanes)
            assertEquals("$w", w.dp, l.content)
            assertNull("$w", l.listMax); assertNull("$w", l.pageMax)
            assertEquals("$w", 16.dp, l.listPadding)
            assertEquals("$w", 1, l.columns(170.dp))
        }
    }

    @Test fun betweenAPhoneAndTwoPanesIsOneCenteredColumnBesideTheRail() {
        for (w in listOf(600, 680, 799)) {
            val l = HubLayout(w.dp)
            assertTrue("$w", l.wide); assertFalse("$w", l.twoPanes)
            assertEquals((w - 80).dp, l.content)
            assertEquals(640.dp, l.listMax); assertEquals(640.dp, l.pageMax)
            assertEquals("$w", 1, l.columns(170.dp))
        }
        assertEquals(16.dp, HubLayout(600.dp).listPadding)
        assertEquals(46.dp, HubLayout(780.dp).listPadding)
    }

    /** The Pixel Tablet both ways, a Galaxy Tab, a 7-inch tablet sideways, a big window: a phone's width for each pane. */
    @Test fun fullScreenTabletsGetTwoComfortablePanes() {
        for (w in listOf(800, 834, 960, 1024, 1280, 1366, 1920)) {
            val l = HubLayout(w.dp)
            assertTrue("$w", l.twoPanes)
            assertTrue("$w: ${l.listWidth}", l.listWidth in 340.dp..420.dp)
            assertTrue("$w: the page", l.content - l.listWidth >= 380.dp)
            assertNull("the list fills its pane at $w", l.listMax)
            assertEquals(720.dp, l.pageMax)
        }
        assertEquals("one column of results upright", 1, HubLayout(800.dp).columns(240.dp))
        assertEquals("two sideways", 2, HubLayout(1280.dp).columns(240.dp))
    }
}
