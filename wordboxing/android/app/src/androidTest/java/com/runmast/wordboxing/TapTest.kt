package com.runmast.wordboxing

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Build
import android.os.ParcelFileDescriptor
import android.view.InputDevice
import android.view.KeyEvent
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
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.printToString
import androidx.compose.ui.text.TextLayoutResult
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.espresso.intent.Intents
import androidx.test.espresso.intent.Intents.intending
import androidx.test.espresso.intent.matcher.IntentMatchers.isInternal
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.runmast.wordboxing.engine.Bot
import org.hamcrest.Matchers.not
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The tap test: taps every control in Word Boxing and fails on any tap that changes nothing, the way wordboxing/ios
 * TapTest.swift does on the iPhone and Slate's TapTest.kt does on Android. A tap "changes something" when the screen's
 * semantics tree changes or the app sends something out (share, links), which the test catches instead of opening. At the
 * end, every tappable control the test ever saw must have been tapped.
 *
 * Runs on the wordboxing-test emulator, one test at a time, through ServiceHouse's `android.py tap-test wordboxing`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()

    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    private fun launch(vararg extra: Pair<String, String>) {
        val i = Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("wbReset", true).putExtra("wbNoGames", true).putExtra("wbFast", true).putExtra("wbSeed", "42")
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

    /** Groups like key-B and plan-row-2 count as one control each for coverage. */
    private fun group(tag: String) = when {
        tag.startsWith("key-") -> "key"
        tag.startsWith("plan-row-") -> "plan-row"
        else -> tag
    }

    private fun snapshot(): String {
        compose.onAllNodes(tagged.and(tappable), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)
            .forEach { seen += group(it.config[SemanticsProperties.TestTag]) }
        return compose.onAllNodes(isRoot(), useUnmergedTree = true).printToString(Int.MAX_VALUE)
    }

    private fun exists(tag: String) =
        compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()

    private fun enabled(tag: String) = exists(tag) &&
        node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Disabled) == null

    private fun waitFor(what: String, ms: Long = 15000, ok: () -> Boolean) {
        val end = System.currentTimeMillis() + ms
        while (!ok()) {
            if (System.currentTimeMillis() > end) fail("Timed out waiting for $what")
            Thread.sleep(100); compose.waitForIdle()
        }
    }

    private fun node(tag: String): SemanticsNodeInteraction = compose.onNode(hasTestTag(tag), useUnmergedTree = true)

    /** On a tablet the menus and buttons sit in the middle of the screen, not against one side. */
    private fun centered(tag: String) {
        waitFor("$tag to appear") { exists(tag) }
        val screen = compose.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes().first().boundsInRoot
        val b = node(tag).fetchSemanticsNode().boundsInRoot
        assertEquals("$tag is in the middle of the screen", screen.center.x, b.center.x, screen.width * 0.02f)
        assertTrue("$tag keeps to a reading width", b.width < screen.width * 0.85f)
    }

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

    /** A hold-to-do control (the knockout, hold to reveal): press until the bar fills. */
    private fun hold(tag: String) = tap(tag) { it.performTouchInput { longClick(durationMillis = 1200) } }

    private fun typeWord(word: String) { for (c in word) tap("key-$c") }

    // A match against the computer, played by tapping: jab letters in order until the word shows, then knock it out.

    private val order = "EASRIOTLNUDCYPMHGBKFWVZJXQ"

    private fun theirLetter(i: Int) = node("their-$i").fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)
        ?.firstOrNull()?.takeIf { it.length == 1 }

    private fun playComputerRoundsUntilOver(firstKnockoutPractice: Boolean) {
        var practised = !firstKnockoutPractice
        while (true) {
            waitFor("my swing, the round's end or the match's end", 30000) {
                exists("finish-title") || exists("round-title") || exists("pick-title") || enabled("knockout")
            }
            when {
                exists("finish-title") -> return
                exists("round-title") -> tap("next-round")
                exists("pick-title") -> { tap("pick-random"); tap("pick-submit") }
                else -> {
                    val shown = (0 until 5).map(::theirLetter)
                    if (!practised) {
                        // Open the knockout, type a letter, take it back, and cancel: nothing is thrown.
                        hold("knockout")
                        tap("key-Q"); tap("key-delete"); tap("solve-cancel")
                        practised = true
                    } else if (null !in shown) {
                        hold("knockout"); tap("solve-throw")
                    } else {
                        val letter = order.first { enabled("key-$it") }
                        tap("key-$letter")
                    }
                }
            }
        }
    }

    // Tablets: `android.py tap-test wordboxing --tablet` passes tablet=1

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

    private fun letRotationGo() =
        InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)

    /** What a tile shows: one letter, or "blank" / "hidden". */
    private fun desc(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull() ?: ""

    private fun waitMySwing() = waitFor("my swing", 30000) { enabled("knockout") }

    /** Width in dp of what's on screen. */
    private fun widthDp(tag: String): Float {
        val n = node(tag).fetchSemanticsNode()
        return n.size.width / InstrumentationRegistry.getInstrumentation().targetContext.resources.displayMetrics.density
    }

    /**
     * A tablet turns mid-match: a half-typed word, a jab and a half-filled knockout are kept, the match plays on sideways
     * to its end, and the finish shows both ways round. Skipped on phones, which stay upright.
     */
    @Test fun tabletTurnsMidMatch() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch()
        try {
            turn(portrait = true)
            snap("t01-home"); centered("home-computer")
            tap("home-computer"); snap("t02-setup"); centered("setup-start")
            tap("setup-start")
            typeWord("CRA")
            snap("t03-pick")
            turn(portrait = false)
            assertEquals("the typed letters are kept through the turn", "CRA", (0..2).joinToString("") { desc("pick-$it") })
            snap("t04-pick-side")
            typeWord("NE"); tap("pick-submit")
            waitMySwing()
            tap("key-S"); waitMySwing()
            snap("t05-fight-side")
            hold("knockout")
            val blank = (0 until 5).first { theirLetter(it) == null }
            tap("key-P")
            snap("t06-knockout-side")
            turn(portrait = true)
            assertTrue("the knockout stays open through the turn", exists("solve-throw"))
            assertEquals("the letter in the blank is kept through the turn", "P", desc("their-$blank"))
            snap("t07-knockout")
            tap("solve-cancel")
            assertTrue("the jab is kept through the turn", desc("key-S") != "S")
            snap("t08-fight")
            tap("leave"); snap("t09-leave"); tap("forfeit-no")
            turn(portrait = false)
            playComputerRoundsUntilOver(firstKnockoutPractice = false)
            Thread.sleep(3000)
            snap("t11-finish-side")
            turn(portrait = true)
            assertTrue("the finish is kept through the turn", exists("finish-title"))
            snap("t12-finish")
            turn(portrait = false)
            tap("finish-home")
            snap("t13-home-side"); centered("home-computer")
        } finally { letRotationGo() }
    }

    /** The other screens, both ways round: the three-word plan (kept through a turn), the hand-off, the menu and its pages. */
    @Test fun tabletOtherScreens() {
        assumeTrue("tablet only", isTablet)
        launch()
        try {
            turn(portrait = true)
            tap("home-passplay"); tap("mode-advanced"); snap("t20-setup-passplay")
            tap("setup-start")
            typeWord("CRANE"); typeWord("SPLI")
            snap("t21-plan")
            turn(portrait = false)
            assertEquals("the plan is kept through the turn", "SPLI", (0..3).joinToString("") { desc("plan1-$it") })
            snap("t22-plan-side")
            typeWord("T"); typeWord("DOUGH"); tap("plan-submit")
            snap("t23-handoff-side")
            turn(portrait = true)
            snap("t24-handoff")
            tap("leave")
            if (exists("forfeit-yes")) tap("forfeit-yes")
            if (exists("finish-home")) tap("finish-home")
            for (side in listOf("", "-side")) {
                turn(portrait = side.isEmpty())
                tap("menu"); snap("t25-menu$side"); centered("menu-howto")
                tap("menu-howto"); snap("t26-howto$side"); tap("back")
                tap("menu-about"); snap("t27-about$side"); tap("back")
                tap("back")
            }
        } finally { letRotationGo() }
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch wbNarrow) gets the phone layout, and plays. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch("wbNarrow" to "507")
        try {
            turn(portrait = true)
            snap("t30-narrow-home")
            tap("home-computer"); tap("setup-start")
            assertEquals("the phone's keys", 38f, widthDp("key-Q"), 1f)
            typeWord("CRANE"); tap("pick-submit")
            waitMySwing()
            assertEquals("the phone's tiles", 58f, widthDp("their-0"), 1f)
            snap("t31-narrow-fight")
            tap("key-S")
        } finally { letRotationGo() }
    }

    /**
     * A real keyboard to Android: a USB one made by the system's `uinput` tool, so the device's configuration changes the
     * way it does when someone connects or removes one. Closing it is pulling it out.
     */
    private class PluggedKeyboard : AutoCloseable {
        private val ends = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommandRw("uinput -")
        private val out = ParcelFileDescriptor.AutoCloseOutputStream(ends[1])
        private val codes = mapOf('Q' to 16, 'W' to 17, 'E' to 18, 'R' to 19, 'T' to 20, 'Y' to 21, 'U' to 22, 'I' to 23, 'O' to 24, 'P' to 25,
            'A' to 30, 'S' to 31, 'D' to 32, 'F' to 33, 'G' to 34, 'H' to 35, 'J' to 36, 'K' to 37, 'L' to 38,
            'Z' to 44, 'X' to 45, 'C' to 46, 'V' to 47, 'B' to 48, 'N' to 49, 'M' to 50, '\n' to 28)

        init {
            // 100 = the kinds of event it sends (1: keys); 101 = its keys: letters, Return, Delete, space, Escape, the arrows.
            // No OK key: with one, Android takes the arrows for a direction pad and doesn't count this as a keyboard.
            val keys = codes.values + listOf(1, 14, 57, 103, 105, 106, 108)
            send("""{"id":1,"command":"register","name":"Word Boxing test keyboard","vid":6353,"pid":11538,"bus":"usb",
                "configuration":[{"type":100,"data":[1]},{"type":101,"data":$keys}]}""")
        }

        private fun send(json: String) { out.write((json + "\n").toByteArray()); out.flush() }
        fun press(c: Char) { val k = codes.getValue(c); send("""{"id":1,"command":"inject","events":[1,$k,1,0,0,0,1,$k,0,0,0,0]}""") }
        override fun close() { out.close(); ends[0].close() }
    }

    private fun keyboardAttached(): Boolean {
        var kind = 0
        scenario.onActivity { kind = it.resources.configuration.keyboard }
        return kind == Configuration.KEYBOARD_QWERTY
    }

    private fun plugIn(): PluggedKeyboard {
        val k = PluggedKeyboard()
        try { waitFor("Android to see the keyboard") { keyboardAttached() } } catch (e: AssertionError) { throw AssertionError(e.message + why(), e) }
        Thread.sleep(1000); compose.waitForIdle()
        return k
    }

    /** For the failure message: what Android thinks is plugged in (type 2 is a letter keyboard). */
    private fun why() = ". It has: " + InputDevice.getDeviceIds().toList().mapNotNull { InputDevice.getDevice(it) }
        .joinToString { "${it.name} (type ${it.keyboardType})" }

    private fun PluggedKeyboard.pullOut() {
        close()
        waitFor("Android to see the keyboard go") { !keyboardAttached() }
        Thread.sleep(1000); compose.waitForIdle()
    }

    /** Connecting or removing a keyboard mid-match keeps the match and what's typed. */
    @Test fun keyboardPluggedInMidMatchKeepsIt() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch()
        assertTrue("no keyboard to begin with, so connecting one is a change", !keyboardAttached())
        tap("home-computer"); tap("setup-start")
        typeWord("CRA")
        val picking = plugIn()
        assertTrue("connecting a keyboard keeps the match", exists("pick-title"))
        assertEquals("connecting a keyboard keeps the letters", "CRA", (0..2).joinToString("") { desc("pick-$it") })
        picking.press('N'); picking.press('E')
        waitFor("the keyboard to type N and E") { (0 until 5).joinToString("") { desc("pick-$it") } == "CRANE" }
        snap("t50-keyboard-plugged-in")
        picking.pullOut()
        assertTrue("removing the keyboard keeps the match", exists("pick-title"))
        assertEquals("removing the keyboard keeps the letters", "CRANE", (0 until 5).joinToString("") { desc("pick-$it") })
        tap("pick-submit"); waitMySwing()
        tap("key-S"); waitMySwing()
        val fighting = plugIn()
        assertTrue("connecting a keyboard keeps the fight", exists("fight-banner"))
        assertTrue("and the jabs", desc("key-S") != "S")
        fighting.pullOut()
        assertTrue("removing the keyboard keeps the fight", exists("fight-banner"))
        assertTrue("and the jabs", desc("key-S") != "S")
    }

    /** Tap the letters, then press Return on the keyboard: the first press counts. */
    @Test fun returnWorksRightAfterATouch() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch()
        tap("home-computer"); tap("setup-start")
        typeWord("CRANE")
        val keyboard = plugIn()
        try {
            val inst = InstrumentationRegistry.getInstrumentation()
            inst.setInTouchMode(true); Thread.sleep(500)
            keyboard.press('\n')
            waitFor("the first Return after a touch to lock the word in", 6000) { exists("fight-banner") }
            waitMySwing()
            inst.setInTouchMode(true); Thread.sleep(500)
            keyboard.press('\n')
            waitFor("the first Return after a touch to open the knockout", 6000) { exists("solve-throw") }
        } finally { keyboard.pullOut(); InstrumentationRegistry.getInstrumentation().setInTouchMode(true) }
    }

    /** A hardware keyboard (a tablet's, mostly, but any phone can have one): letters type, Delete erases, Enter submits. */
    @Test fun hardwareKeyboardTypes() {
        launch()
        val inst = InstrumentationRegistry.getInstrumentation()
        fun press(c: Char) = inst.sendKeyDownUpSync(KeyEvent.KEYCODE_A + (c - 'A'))
        tap("home-computer"); tap("setup-start")
        waitFor("the pick screen") { exists("pick-title") }
        for (c in "CRANX") press(c)
        waitFor("typing CRANX to fill the tiles") { (0 until 5).joinToString("") { desc("pick-$it") } == "CRANX" }
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to take the X back out") { desc("pick-4") == "blank" }
        press('E')
        waitFor("E in the last tile") { desc("pick-4") == "E" }
        snap("t40-keyboard-pick")
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to lock the word in") { exists("fight-banner") }
        waitMySwing()
        press('S')
        waitFor("typing S to jab S") { desc("key-S") != "S" }
        waitMySwing()
        // The knockout: Enter opens it, letters fill the blanks, Delete takes one back, Escape closes it.
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to open the knockout") { exists("solve-throw") }
        val blank = (0 until 5).first { theirLetter(it) == null }
        press('P')
        waitFor("P in the first blank") { desc("their-$blank") == "P" }
        snap("t41-keyboard-knockout")
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to take the P back out") { desc("their-$blank") != "P" }
        inst.sendKeyDownUpSync(KeyEvent.KEYCODE_ESCAPE)
        waitFor("Escape to close the knockout") { !exists("solve-throw") }
    }

    private fun textOf(tag: String): TextLayoutResult {
        val out = mutableListOf<TextLayoutResult>()
        node(tag).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!(out)
        return out.first()
    }

    /** Against the computer your corner is "YOUR CORNER", and the hint under the word shows all of its words. */
    @Test fun pickScreenReadsRight() {
        launch()
        tap("home-computer"); tap("setup-start")
        waitFor("the pick screen") { exists("pick-title") }
        snap("t60-pick")
        assertEquals("YOUR CORNER", textOf("pick-corner").layoutInput.text.text)
        val hint = textOf("pick-status-label")
        assertEquals("LOWER TOTAL SWINGS FIRST", hint.layoutInput.text.text)
        // Not hasVisualOverflow: it was true on a tablet that showed every word. This asks whether the last word is drawn, inside its box.
        val last = hint.lineCount - 1
        val seen = "lines ${hint.lineCount}, box ${hint.size}, text ${hint.multiParagraph.width} x ${hint.multiParagraph.height}"
        assertFalse("the hint lost its last words: $seen", hint.multiParagraph.didExceedMaxLines)
        assertEquals("the hint stops early: $seen", hint.layoutInput.text.length, hint.getLineEnd(last, visibleEnd = true))
        assertTrue("the hint runs out of its box: $seen",
            (0..last).all { hint.getLineRight(it) - hint.getLineLeft(it) <= hint.size.width + 1f } && hint.getLineBottom(last) <= hint.size.height + 1f)
    }

    // The tests

    @Test fun everyControlDoesSomething() {
        launch()

        // Home and the menu.
        tap("leaderboards")
        tap("menu"); tap("menu-howto"); tap("back")
        tap("menu-leaderboards")
        tap("menu-haptics"); tap("menu-haptics")
        tap("menu-about"); tap("link-web"); tap("link-shelf"); tap("link-privacy"); tap("back")
        tap("back")

        // Spar the computer: every level and rule, then a whole match.
        tap("home-computer")
        for (l in Bot.Level.entries.reversed()) tap("level-${l.name}")
        tap("mode-advanced"); tap("mode-beginner")
        tap("back")
        tap("home-computer"); tap("setup-start")
        typeWord("CRANX"); tap("pick-submit") // not a word: the tiles shake and say so
        tap("key-delete"); tap("key-E")
        tap("pick-submit")
        playComputerRoundsUntilOver(firstKnockoutPractice = true)

        // The finish: share, rematch, leave the rematch (keep boxing, then forfeit), home.
        tap("finish-share")
        tap("finish-rematch")
        tap("pick-random"); tap("pick-submit")
        // One jab first: leaving before anyone has swung just goes home.
        waitFor("my swing", 30000) { enabled("knockout") }
        tap("key-${order.first { enabled("key-$it") }}")
        tap("leave"); tap("forfeit-no")
        tap("leave"); tap("forfeit-yes")
        waitFor("the finish") { exists("finish-title") }
        tap("finish-home")

        // Pass & Play, Advanced: names, both plans, a jab, the hand-offs, and two knockouts.
        tap("home-passplay")
        tap("name-red") { it.performClick(); it.performTextReplacement("Ann") }
        tap("name-blue") { it.performClick(); it.performTextReplacement("Bo") }
        Espresso.closeSoftKeyboard()
        tap("mode-advanced")
        tap("setup-start")
        val plans = mapOf("Ann" to listOf("CRANE", "SPLIT", "DOUGH"), "Bo" to listOf("FOGGY", "WHIST", "PLUCK"))
        // Red plans, with a detour to row 3 and back.
        tap("plan-row-2"); tap("plan-row-0")
        for (w in plans["Ann"]!!) typeWord(w)
        tap("plan-submit")
        hold("handoff-reveal")
        for (w in plans["Bo"]!!) typeWord(w)
        tap("plan-submit")
        var round = 0
        while (!exists("finish-title")) {
            hold("handoff-reveal")
            // Whoever swings first jabs a letter, passes, and the other knocks the first one out (they know the plan).
            val first = node("fight-banner").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text)?.joinToString() ?: ""
            val firstIsAnn = first.startsWith("Ann")
            tap("key-${('Q'..'Z').first { enabled("key-$it") }}")
            tap("pass-phone")
            hold("handoff-reveal")
            hold("knockout")
            val target = (if (firstIsAnn) plans["Ann"] else plans["Bo"])!![round]
            for (i in 0 until 5) if (theirLetter(i) == null) tap("key-${target[i]}")
            tap("solve-throw")
            waitFor("the round's end") { exists("next-round") || exists("finish-title") }
            if (exists("next-round")) tap("next-round")
            round++
        }
        waitFor("the finish") { exists("finish-title") }
        tap("finish-home")

        val missed = seen - tapped
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** The test must catch a control that does nothing: with the menu button broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch("wbBreak" to "menu")
        try {
            tap("menu")
        } catch (e: AssertionError) {
            assertTrue(e.message!!, e.message!!.contains("Tapping menu changed nothing"))
            return
        }
        fail("The broken menu button wasn't caught")
    }
}
