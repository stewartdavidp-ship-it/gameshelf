package com.runmast.slate

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Build
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Surface
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.printToString
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.espresso.intent.Intents
import androidx.test.espresso.intent.Intents.intending
import androidx.test.espresso.intent.matcher.IntentMatchers.isInternal
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import com.runmast.slate.engine.DayKey
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Mode
import com.runmast.slate.engine.Slate
import org.hamcrest.Matchers.not
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The tap test (decision 5, David 2026-12-09): taps every control in Slate and fails on any tap that changes nothing,
 * the way slate/ios TapTest.swift does on the iPhone. A tap "changes something" when the screen's semantics tree changes
 * (ignoring the once-a-second countdown) or the app sends something out (share, links), which the test catches instead
 * of opening. At the end, every tappable control the test ever saw must have been tapped.
 *
 * Runs on the slate-test emulator, one test at a time, through ServiceHouse's `android.py tap-test slate`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    private val day = DayKey(2026, 3, 1)
    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Buttons that are alternatives to each other: one run can only take one path through the dialog. */
    private val alternatives = mapOf("ask-reminder-yes" to "ask-reminder-no")

    private fun launch(vararg extra: Pair<String, String>) {
        val i = Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("slateDay", day.toString()).putExtra("slateReset", true).putExtra("slateNoGames", true)
            .putExtra("slateSkipTutorial", true)
        for ((k, v) in extra) i.putExtra(k, v)
        scenario = ActivityScenario.launch(i)
        compose.waitForIdle()
    }

    @Before fun stubOutgoing() {
        Intents.init()
        intending(not(isInternal())).respondWith(Instrumentation.ActivityResult(Activity.RESULT_OK, null))
    }

    @After fun done() {
        if (::scenario.isInitialized) scenario.close()
        Intents.release()
    }

    // Reading the screen

    private val tagged = SemanticsMatcher("has a test tag") { it.config.getOrNull(SemanticsProperties.TestTag) != null }
    private val tappable = SemanticsMatcher("can be tapped") { SemanticsActions.OnClick in it.config }

    /** Groups like tile-3-2 and key-B count as one control each for coverage. */
    private fun group(tag: String) = when {
        tag.startsWith("tile-") -> "tile"
        tag.startsWith("key-") -> "key"
        else -> tag
    }

    private fun snapshot(): String {
        compose.onAllNodes(tagged.and(tappable), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)
            .forEach { seen += group(it.config[SemanticsProperties.TestTag]) }
        return compose.onAllNodes(isRoot(), useUnmergedTree = true).printToString(Int.MAX_VALUE)
            .replace(Regex("""Next Slate in \d+h \d+m \d+s"""), "Next Slate in …")
    }

    private fun exists(tag: String) =
        compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()

    private fun waitFor(what: String, ms: Long = 8000, ok: () -> Boolean) {
        val end = System.currentTimeMillis() + ms
        while (!ok()) {
            if (System.currentTimeMillis() > end) fail("Timed out waiting for $what")
            Thread.sleep(100); compose.waitForIdle()
        }
    }

    /** Waits until nothing on screen has changed for a while: a word check and its cascade have played out. */
    private fun settle(quietMs: Long = 1500) {
        var last = snapshot(); var since = System.currentTimeMillis()
        val end = since + 20000
        while (System.currentTimeMillis() - since < quietMs) {
            if (System.currentTimeMillis() > end) fail("The screen never settled")
            Thread.sleep(100); compose.waitForIdle()
            val now = snapshot()
            if (now != last) { last = now; since = System.currentTimeMillis() }
        }
    }

    private fun node(tag: String): SemanticsNodeInteraction = compose.onNode(hasTestTag(tag), useUnmergedTree = true)

    /** Taps a control and fails if nothing changed within 8 seconds. */
    private fun tap(tag: String, action: (SemanticsNodeInteraction) -> Unit = { it.performClick() }) {
        // A message that's about to fade would count as a change, so wait for it to go first.
        waitFor("the last message to clear", 5000) { !exists("toast") }
        waitFor("$tag to appear") { exists(tag) }
        val before = snapshot()
        val sent = Intents.getIntents().size
        action(node(tag))
        tapped += group(tag)
        val end = System.currentTimeMillis() + 8000
        while (true) {
            compose.waitForIdle()
            if (Intents.getIntents().size > sent || snapshot() != before) return
            if (System.currentTimeMillis() > end) throw AssertionError("Tapping $tag changed nothing")
            Thread.sleep(100)
        }
    }

    private fun back() { Espresso.pressBack(); compose.waitForIdle() }

    private fun desc(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull() ?: ""
    private fun isSelected(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true

    // Tablets: `android.py tap-test slate --tablet` passes tablet=1

    private val isTablet get() = InstrumentationRegistry.getArguments().getString("tablet") == "1"

    /**
     * Saves a screenshot to the app's files/snaps folder; ServiceHouse's tap test brings them back with the log. On a
     * tablet the names start with "tablet-".
     */
    private fun snap(name: String) {
        val inst = InstrumentationRegistry.getInstrumentation()
        compose.waitForIdle()
        val bmp = inst.uiAutomation.takeScreenshot() ?: return
        val dir = inst.targetContext.getExternalFilesDir("snaps") ?: return
        dir.mkdirs()
        File(dir, (if (isTablet) "tablet-" else "") + "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** Turns the device until the app's window is upright (portrait) or sideways, whichever way round the screen is. */
    private fun turn(portrait: Boolean) {
        val ui = InstrumentationRegistry.getInstrumentation().uiAutomation
        for (r in listOf(Surface.ROTATION_0, Surface.ROTATION_90, Surface.ROTATION_270)) {
            ui.setRotation(r)
            Thread.sleep(1500); compose.waitForIdle()
            var upright = false
            scenario.onActivity { upright = it.window.decorView.height > it.window.decorView.width }
            if (upright == portrait) return
        }
        fail("Couldn't turn the tablet ${if (portrait) "upright" else "sideways"}")
    }

    private fun selectedTile(): String? {
        for (r in 0 until Slate.WORD_COUNT) for (c in 0 until Slate.WORD_LENGTH) if (isSelected("tile-$r-$c")) return "tile-$r-$c"
        return null
    }

    /** Fills every blank square with the right letter, word by word, so the game ends in a win. */
    private fun solveAll(words: List<String>) {
        for (r in 0 until Slate.WORD_COUNT) {
            for (c in 0 until Slate.WORD_LENGTH) {
                val tile = "tile-$r-$c"
                if (!desc(tile).endsWith("blank")) continue
                if (!isSelected(tile)) tap(tile)
                tap("key-${words[r][c]}")
            }
            settle()
        }
    }

    /**
     * A tablet turns mid-game: the guess and the picked square are kept, the game plays on sideways to its end, and the
     * results show sideways and upright. Skipped on phones, which stay upright.
     */
    @Test fun tabletTurnsMidGame() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch()
        try {
            turn(portrait = true)
            snap("1-portrait")
            val words = Game.daily(day, Mode.easy).words
            val c = words[0].indexOfFirst { !Slate.isVowel(it) }
            tap("tile-0-$c"); tap("key-${words[0][c]}")
            val picked = selectedTile()
            snap("2-portrait-midgame")
            turn(portrait = false)
            snap("3-landscape-midgame")
            assertTrue("the guess is kept through the turn", desc("tile-0-$c").endsWith("your ${words[0][c]}"))
            assertTrue("the picked square is kept through the turn", selectedTile() == picked)
            tap("menu"); snap("4-landscape-menu"); back()
            solveAll(words)
            waitFor("the results sheet, sideways") { exists("finish") }
            Thread.sleep(800)
            snap("5-landscape-results")
            tap("close-finish") { it.performScrollTo().performClick() }
            tap("ask-reminder-no")
            snap("6-landscape-finished")
            turn(portrait = true)
            waitFor("the finished game, upright") { exists("see-results") }
            snap("7-portrait-finished")
            tap("see-results")
            Thread.sleep(800)
            snap("8-portrait-results")
        } finally {
            InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)
        }
    }

    /** A hardware keyboard (a tablet's, mostly, but any phone can have one): a letter goes in the first open square,
     *  Delete takes it back out, Enter moves to the next word. */
    @Test fun hardwareKeyboardTypes() {
        launch()
        val inst = InstrumentationRegistry.getInstrumentation()
        val c = (0 until Slate.WORD_LENGTH).first { desc("tile-0-$it").endsWith("blank") }
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_B)
        waitFor("typing B to fill the first open square") { desc("tile-0-$c").endsWith("your B") }
        snap("10-keyboard-typed")
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to take the B back out and pick its square") { desc("tile-0-$c").endsWith("blank") && isSelected("tile-0-$c") }
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to pick the next word's first open square") { selectedTile()?.startsWith("tile-1-") == true }
    }

    /** A touch the way the screen sends it, through Android itself: Compose's own test clicks skip Android's "touch mode". */
    private fun touch(tag: String) {
        val at = node(tag).fetchSemanticsNode().boundsInWindow.center
        val inst = InstrumentationRegistry.getInstrumentation()
        val down = SystemClock.uptimeMillis()
        for ((what, time) in listOf(MotionEvent.ACTION_DOWN to down, MotionEvent.ACTION_UP to down + 60)) {
            val e = MotionEvent.obtain(down, time, what, at.x, at.y, 0)
            inst.sendPointerSync(e); e.recycle()
        }
        compose.waitForIdle()
    }

    /**
     * A real keyboard to Android, as in Word Boxing's tap test: a USB one made by the system's `uinput` tool, so the device's
     * configuration changes the way it does when someone connects or removes one. Closing it is pulling it out.
     */
    private class PluggedKeyboard : AutoCloseable {
        private val ends = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommandRw("uinput -")
        private val out = ParcelFileDescriptor.AutoCloseOutputStream(ends[1])

        init {
            // 100 = the kinds of event it sends (1: keys); 101 = its keys: Escape, Delete, Tab, Return, space, the arrows, letters.
            // No OK key (353): with one, Android takes the arrows for a direction pad and doesn't count this as a keyboard.
            val keys = listOf(1, 14, TAB, RETURN, 57, 103, 105, 106, 108) + (16..25) + (30..38) + (44..50)
            send("""{"id":1,"command":"register","name":"Slate test keyboard","vid":6353,"pid":11538,"bus":"usb",
                "configuration":[{"type":100,"data":[1]},{"type":101,"data":$keys}]}""")
        }

        private fun send(json: String) { out.write((json + "\n").toByteArray()); out.flush() }
        fun press(code: Int) = send("""{"id":1,"command":"inject","events":[1,$code,1,0,0,0,1,$code,0,0,0,0]}""")
        override fun close() { out.close(); ends[0].close() }

        companion object { const val TAB = 15; const val RETURN = 28; const val B = 48 }
    }

    private fun keyboardAttached(): Boolean {
        var kind = 0
        scenario.onActivity { kind = it.resources.configuration.keyboard }
        return kind == Configuration.KEYBOARD_QWERTY
    }

    private fun plugIn(): PluggedKeyboard {
        val k = PluggedKeyboard()
        try { waitFor("Android to see the keyboard") { keyboardAttached() } } catch (e: AssertionError) {
            // Type 2 is a letter keyboard; anything else and the configuration doesn't change, so the test proves nothing.
            val has = InputDevice.getDeviceIds().toList().mapNotNull { InputDevice.getDevice(it) }.joinToString { "${it.name} (type ${it.keyboardType})" }
            throw AssertionError("${e.message}. It has: $has", e)
        }
        Thread.sleep(1000); compose.waitForIdle()
        return k
    }

    private fun PluggedKeyboard.pullOut() {
        close()
        waitFor("Android to see the keyboard go") { !keyboardAttached() }
        Thread.sleep(1000); compose.waitForIdle()
    }

    /** Connecting or removing a keyboard mid-game doesn't restart the screen: the guess and the picked square stay. */
    @Test fun keyboardPluggedInKeepsTheGame() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch()
        assertTrue("no keyboard to begin with, so connecting one is a change", !keyboardAttached())
        // A word with three blanks or more, so two letters never fill it (a full word is checked at once).
        val row = (0 until Slate.WORD_COUNT).first { r -> (0 until Slate.WORD_LENGTH).count { desc("tile-$r-$it").endsWith("blank") } >= 3 }
        val open = (0 until Slate.WORD_LENGTH).filter { desc("tile-$row-$it").endsWith("blank") }
        tap("tile-$row-${open[0]}"); tap("key-T")
        var screen: MainActivity? = null
        scenario.onActivity { screen = it }
        fun kept(when_: String, letters: String) {
            assertEquals("the letters after $when_", letters, letters.indices.joinToString("") { desc("tile-$row-${open[it]}").last().toString() })
            assertEquals("the picked square after $when_", "tile-$row-${open[letters.length]}", selectedTile())
            scenario.onActivity { assertTrue("the screen restarted after $when_", it === screen) }
        }
        kept("typing", "T")
        val keyboard = plugIn()
        try {
            kept("connecting a keyboard", "T")
            keyboard.press(PluggedKeyboard.B)
            waitFor("the keyboard to type B") { desc("tile-$row-${open[1]}").endsWith("your B") }
            snap("12-keyboard-plugged-in")
        } finally { keyboard.pullOut() }
        kept("removing the keyboard", "TB")
    }

    /**
     * Touch a square, then press Return on a real keyboard: the first press counts, and goes to the next word. The second
     * time round, Tab had moved Android's own focus to a button before the touch.
     */
    @Test fun returnWorksRightAfterATouch() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch()
        val c = (0 until Slate.WORD_LENGTH).first { desc("tile-0-$it").endsWith("blank") }
        val keyboard = plugIn()
        try {
            val lost = mutableListOf<String>()
            for (how in listOf("a touch", "touch, Tab, touch")) {
                if (isSelected("tile-0-$c")) touch("tile-0-$c")   // a Return lost the first time round left it picked
                if (how != "a touch") {
                    touch("tile-0-$c")
                    waitFor("a touch to pick the square") { isSelected("tile-0-$c") }
                    keyboard.press(PluggedKeyboard.TAB); Thread.sleep(500); compose.waitForIdle()
                    touch("tile-0-$c")   // picked already, so this puts it down again
                    waitFor("a touch to put the square down") { !isSelected("tile-0-$c") }
                }
                touch("tile-0-$c")
                waitFor("a touch to pick the square ($how)") { isSelected("tile-0-$c") }
                scenario.onActivity { assertTrue("a real touch puts Android in touch mode", it.window.decorView.isInTouchMode) }
                keyboard.press(PluggedKeyboard.RETURN)
                Thread.sleep(1500); compose.waitForIdle()
                if (selectedTile()?.startsWith("tile-1-") != true) lost += "$how (picked: ${selectedTile()})"
            }
            assertTrue("the first Return was lost after: $lost", lost.isEmpty())
        } finally { keyboard.pullOut() }
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch slateNarrow) gets the phone layout, and plays. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch("slateNarrow" to "507")
        try {
            turn(portrait = true)
            snap("9-split-half")
            val words = Game.daily(day, Mode.easy).words
            val c = words[0].indexOfFirst { !Slate.isVowel(it) }
            tap("tile-0-$c"); tap("key-${words[0][c]}")
            assertTrue("the letter is in the square", desc("tile-0-$c").endsWith("your ${words[0][c]}"))
        } finally {
            InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)
        }
    }

    // The tests

    @Test fun everyControlDoesSomething() {
        launch()
        val words = Game.daily(day, Mode.easy).words

        // Before choosing a square, a letter only explains itself; a vowel says it's given.
        tap("key-${words[0].first { !Slate.isVowel(it) }}")
        tap("tile-0-${words[0].indexOfFirst { Slate.isVowel(it) }}")

        // A clue: hold a letter until the ring fills.
        val clue = words[1].first { !Slate.isVowel(it) }
        tap("key-$clue") { it.performTouchInput { longClick(durationMillis = 1000) } }
        settle()

        // Solve all eight words by tapping squares and letters.
        solveAll(words)
        waitFor("the results sheet") { exists("finish") }
        snap("results")

        // The results sheet. Putting it away asks about the reminder, once, after the first win.
        // The sheet scrolls: on a tablet, where the game keeps a phone-shaped window, its lower controls start off screen.
        val scrolled: (SemanticsNodeInteraction) -> Unit = { it.performScrollTo().performClick() }
        tap("finish-leaderboard", scrolled)
        tap("share", scrolled)
        tap("close-finish", scrolled)
        tap("ask-reminder-no")
        tap("see-results")
        tap("reminder-switch", scrolled)
        tap("reminder-switch", scrolled)
        tap("finish-streak", scrolled)
        tap("back")

        // The top bar.
        tap("stats"); tap("back")
        tap("leaderboards")

        // The menu.
        tap("menu"); tap("menu-how")
        tap("tutorial-next"); tap("tutorial-next"); tap("tutorial-next")
        tap("tutorial-rules"); tap("back")
        tap("tutorial-next")

        tap("menu"); tap("menu-mode"); tap("mode-hard"); tap("mode-easy"); tap("mode-done")

        tap("menu"); tap("menu-reminder"); tap("reminder-toggle")
        tap("reminder-time"); tap("time-ok"); tap("reminder-toggle"); tap("reminder-done")

        tap("menu"); tap("menu-haptics"); tap("menu-haptics"); back()

        tap("menu"); tap("menu-about"); tap("link-web"); tap("link-shelf"); tap("link-privacy"); tap("back")

        tap("menu"); tap("menu-practice"); tap("start-practice")
        waitFor("practice") { exists("back-to-today") }
        tap("back-to-today")

        val missed = seen - tapped - alternatives.keys
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** The test must catch a control that does nothing: with the menu button broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch("slateBreak" to "menu")
        try {
            tap("menu")
        } catch (e: AssertionError) {
            assertTrue(e.message!!, e.message!!.contains("Tapping menu changed nothing"))
            return
        }
        fail("The broken menu button wasn't caught")
    }

    /** First launch: the intro cards, then Skip. */
    @Test fun firstLaunchTutorial() {
        val i = Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("slateDay", day.toString()).putExtra("slateReset", true).putExtra("slateNoGames", true)
        scenario = ActivityScenario.launch(i)
        compose.waitForIdle()
        tap("tutorial-next")
        tap("tutorial-skip")
        waitFor("the board") { exists("tile-0-0") }
    }

    /** Tapping a letter you placed takes it back out, and keeps that square picked for the next letter. */
    @Test fun takingALetterBackOut() {
        launch()
        val words = Game.daily(day, Mode.easy).words
        // A word with two blanks or more, so one letter never fills it (a full word is checked at once).
        val row = (0 until Slate.WORD_COUNT).first { r -> (0 until Slate.WORD_LENGTH).count { desc("tile-$r-$it").endsWith("blank") } >= 2 }
        val col = (0 until Slate.WORD_LENGTH).first { desc("tile-$row-$it").endsWith("blank") }
        val tile = "tile-$row-$col"
        val letter = words[row][col]
        tap(tile)
        tap("key-$letter")
        assertTrue(desc(tile), desc(tile).endsWith("your $letter"))
        tap(tile)
        assertTrue(desc(tile), desc(tile).endsWith("blank"))
        assertTrue("$tile isn't picked after taking its letter out", isSelected(tile))
    }

    /** Picking a square changes the hint under the board, and the board must not move (it jumped on a narrow phone). */
    @Test fun boardStaysPutWhenASquareIsPicked() {
        launch()
        val col = (0 until Slate.WORD_LENGTH).first { desc("tile-0-$it").endsWith("blank") }
        val before = node("tile-0-0").fetchSemanticsNode().boundsInRoot
        tap("tile-0-$col")
        compose.waitForIdle()
        assertEquals(before, node("tile-0-0").fetchSemanticsNode().boundsInRoot)
        tap("tile-0-$col")
        compose.waitForIdle()
        assertEquals(before, node("tile-0-0").fetchSemanticsNode().boundsInRoot)
    }
}
