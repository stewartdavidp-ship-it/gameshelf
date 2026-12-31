package com.runmast.wordboxing

import android.view.KeyEvent
import com.runmast.wordboxing.ui.HardwareKeys
import com.runmast.wordboxing.ui.HardwareKeys.Entry
import com.runmast.wordboxing.ui.HardwareKeys.Fight
import com.runmast.wordboxing.ui.HardwareKeys.Key
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** What a hardware keyboard's keys mean, the same rules as the iPhone app's KeyboardTests. */
class HardwareKeysTest {
    private fun fight(key: Key, myTurn: Boolean = true, solving: Boolean = false, full: Boolean = false) =
        HardwareKeys.fight(key, myTurn, solving, full) { it == 'E' }

    @Test fun keyCodes() {
        assertEquals(Key.Letter('A'), HardwareKeys.key(KeyEvent.KEYCODE_A))
        assertEquals(Key.Letter('Z'), HardwareKeys.key(KeyEvent.KEYCODE_Z))
        assertEquals(Key.Erase, HardwareKeys.key(KeyEvent.KEYCODE_DEL))
        assertEquals(Key.Enter, HardwareKeys.key(KeyEvent.KEYCODE_ENTER))
        assertNull(HardwareKeys.key(KeyEvent.KEYCODE_VOLUME_UP))
    }

    @Test fun pickingAWord() {
        assertEquals(Entry.Type('C'), HardwareKeys.entry(Key.Letter('C'), ready = false))
        assertEquals(Entry.Erase, HardwareKeys.entry(Key.Erase, ready = false))
        assertEquals("Enter waits for five letters", Entry.Nothing, HardwareKeys.entry(Key.Enter, ready = false))
        assertEquals(Entry.Submit, HardwareKeys.entry(Key.Enter, ready = true))
        assertEquals(Entry.RowDown, HardwareKeys.entry(Key.Down, ready = false))
    }

    @Test fun aLetterJabsUnlessItsKeyIsOff() {
        assertEquals(Fight.Jab('S'), fight(Key.Letter('S')))
        assertEquals("a letter already tried", Fight.Nothing, fight(Key.Letter('E')))
        assertEquals(Fight.Nothing, fight(Key.Erase))
    }

    @Test fun enterOpensTheKnockoutAndThrowsItOnlyWhenFull() {
        assertEquals(Fight.Open, fight(Key.Enter))
        assertEquals("a tried letter can go in a blank, as on the screen", Fight.Fill('E'), fight(Key.Letter('E'), solving = true))
        assertEquals(Fight.Erase, fight(Key.Erase, solving = true))
        assertEquals("blanks left", Fight.Nothing, fight(Key.Enter, solving = true))
        assertEquals(Fight.Throw, fight(Key.Enter, solving = true, full = true))
        assertEquals(Fight.Close, fight(Key.Escape, solving = true))
    }

    @Test fun nothingHappensOutOfTurn() {
        for (key in listOf(Key.Letter('S'), Key.Erase, Key.Enter, Key.Escape)) {
            assertEquals(Fight.Nothing, fight(key, myTurn = false))
            assertEquals(Fight.Nothing, fight(key, myTurn = false, solving = true, full = true))
        }
    }
}
