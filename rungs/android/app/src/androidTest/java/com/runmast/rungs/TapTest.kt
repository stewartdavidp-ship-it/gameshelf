package com.runmast.rungs

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Build
import android.os.ParcelFileDescriptor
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
import com.runmast.rungs.engine.DayKey
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Puzzle
import com.runmast.rungs.engine.Rungs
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
 * The tap test (decision 5, David 2026-12-09): taps every control in Rungs and fails on any tap that changes nothing, the
 * way rungs/ios TapTest.swift does on the iPhone. A tap "changes something" when the screen's semantics tree changes
 * (ignoring the once-a-second countdown) or the app sends something out (share, links), which the test catches instead of
 * opening. At the end, every tappable control the test ever saw must have been tapped.
 *
 * Runs on the rungs-test emulator, one test at a time, through ServiceHouse's `android.py tap-test rungs`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    // After the website's PRACTICE_START (2026-10-12), so Past climbs has an earlier month to step back to.
    private val day = DayKey(2026, 12, 1)
    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Buttons that are alternatives to each other: one run can only take one path. */
    private val alternatives = mapOf("ask-reminder-yes" to "ask-reminder-no", "play-today-finish" to "play-today")

    private fun intent(vararg extra: Pair<String, String>) =
        Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("rungsDay", day.toString()).putExtra("rungsReset", true).putExtra("rungsNoGames", true)
            .also { i -> for ((k, v) in extra) i.putExtra(k, v) }

    private fun launch(vararg extra: Pair<String, String>) {
        scenario = ActivityScenario.launch(intent(*extra).putExtra("rungsSkipTutorial", true))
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

    /** Groups like word-PUPPY, rung-2, choice-1 and day-2026-11-15 count as one control each for coverage. */
    private fun group(tag: String) = listOf("word-", "rung-", "choice-", "day-").firstOrNull { tag.startsWith(it) }?.dropLast(1) ?: tag

    private fun snapshot(): String {
        compose.onAllNodes(tagged.and(tappable), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)
            .forEach { seen += group(it.config[SemanticsProperties.TestTag]) }
        return compose.onAllNodes(isRoot(), useUnmergedTree = true).printToString(Int.MAX_VALUE)
            .replace(Regex("""Next Rungs in \d+h \d+m \d+s"""), "Next Rungs in …")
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

    /** Waits until nothing on screen has changed for a while: a climb and its lights have played out. */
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
        // Scroll it into view first, as a person would: a control at the bottom of a scrolling sheet is off screen, and a
        // tap there lands on nothing (close-finish on a tall results sheet, 2026-12-10).
        runCatching { node(tag).performScrollTo() }
        compose.waitForIdle()
        val before = snapshot()
        val sent = Intents.getIntents().size
        action(node(tag))
        tapped += group(tag)
        val end = System.currentTimeMillis() + 8000
        while (true) {
            compose.waitForIdle()
            val now = snapshot()
            if (now != before) { lastChange = diff(before, now) }
            if (Intents.getIntents().size > sent || now != before) return
            if (System.currentTimeMillis() > end) throw AssertionError("Tapping $tag changed nothing")
            Thread.sleep(100)
        }
    }

    /** What the last successful tap changed on screen, for a failure message. */
    private var lastChange = ""

    private fun diff(a: String, b: String): String {
        val x = a.lines().map { it.trim() }; val y = b.lines().map { it.trim() }
        return ((x - y.toSet()).map { "- $it" } + (y - x.toSet()).map { "+ $it" }).take(20).joinToString("\n")
    }

    private fun back() { Espresso.pressBack(); compose.waitForIdle() }

    private fun word(p: Puzzle, id: Int) = "word-${p.word(id)}"

    /** Pairs the puzzle's phrases onto the rungs, bottom first, in the given order of pair indexes. The last pair stacks itself. */
    private fun stack(p: Puzzle, order: List<Int>) {
        for ((i, pi) in order.withIndex()) {
            if (i == order.size - 1) { waitFor("the last pair to stack itself") { exists("rung-$i") }; break }
            val (a, b) = p.pairs[pi]
            tap(word(p, a)); tap(word(p, b))
        }
        settle(600)
    }

    /** Solves a puzzle from an empty board and waits for the results sheet. */
    private fun solve(p: Puzzle) {
        stack(p, p.order)
        tap("climb"); settle()
        waitFor("the results sheet") { exists("finish") }
    }

    // Tablets: `android.py tap-test rungs --tablet` passes tablet=1

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val isTablet get() = InstrumentationRegistry.getArguments().getString("tablet") == "1"
    /** The tablet tests' puzzle: Baseball hits, SINGLE BED up to HOMER SIMPSON. */
    private val hitsDay = DayKey(2026, 12, 30)

    /**
     * Saves a screenshot to the app's files/snaps folder; ServiceHouse's tap test brings them back with the log. On a
     * tablet the names start with "tablet-".
     */
    private fun snap(name: String) {
        compose.waitForIdle()
        val bmp = instrumentation.uiAutomation.takeScreenshot() ?: return
        val dir = instrumentation.targetContext.getExternalFilesDir("snaps") ?: return
        dir.mkdirs()
        File(dir, (if (isTablet) "tablet-" else "") + "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** Turns the device until the app's window is upright (portrait) or sideways, whichever way round the screen is. */
    private fun turn(portrait: Boolean) {
        for (r in listOf(Surface.ROTATION_0, Surface.ROTATION_90, Surface.ROTATION_270)) {
            instrumentation.uiAutomation.setRotation(r)
            Thread.sleep(1500); compose.waitForIdle()
            var upright = false
            scenario.onActivity { upright = it.window.decorView.height > it.window.decorView.width }
            if (upright == portrait) return
        }
        fail("Couldn't turn the tablet ${if (portrait) "upright" else "sideways"}")
    }

    private fun letItTurnFreely() = instrumentation.uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)

    private fun <T> config(tag: String, key: androidx.compose.ui.semantics.SemanticsPropertyKey<T>): T? =
        if (exists(tag)) node(tag).fetchSemanticsNode().config.getOrNull(key) else null
    private fun desc(tag: String) = config(tag, SemanticsProperties.ContentDescription)?.firstOrNull() ?: ""
    private fun isPicked(tag: String) = config(tag, SemanticsProperties.Selected) == true
    private fun isOutlined(tag: String) = config(tag, SemanticsProperties.StateDescription) == "outlined"
    private fun box(tag: String) = node(tag).fetchSemanticsNode().boundsInRoot

    // The tests

    /**
     * A tablet turns mid-game: the rungs and the picked word are kept, the game plays on sideways to its end, and the
     * results show sideways and upright. Skipped on phones, which stay upright.
     */
    @Test fun tabletTurnsMidGame() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch("rungsDay" to hitsDay.toString())
        try {
            turn(portrait = true)
            snap("1-portrait")
            val p = Game.daily(hitsDay).puzzle
            val o = p.order
            // The first two pairs go up in the wrong order, so the first climb asks the ladder question.
            fun first(i: Int): Int = p.pairs[o[i]][0]
            fun second(i: Int): Int = p.pairs[o[i]][1]
            tap(word(p, first(1))); tap(word(p, second(1)))
            tap(word(p, first(0))); tap(word(p, second(0)))
            tap(word(p, first(2)))
            snap("2-portrait-midgame")
            assertTrue("upright, the ladder is above the words", box("rung-0").bottom <= box(word(p, first(2))).top)
            val rungs = listOf(desc("rung-0"), desc("rung-1"))
            turn(portrait = false)
            snap("3-landscape-midgame")
            assertEquals("the rungs are kept through the turn", rungs, listOf(desc("rung-0"), desc("rung-1")))
            assertTrue("the picked word is kept through the turn", isPicked(word(p, first(2))))
            assertTrue("sideways, the ladder is left of the words", box("rung-0").right <= box(word(p, first(2))).left)
            tap(word(p, second(2)))
            waitFor("the last pair to stack itself") { exists("rung-3") }
            settle(600)
            snap("4-landscape-full")
            tap("climb"); settle()
            waitFor("the ladder question, sideways") { exists("ladder-question") }
            snap("5-landscape-question")
            tap("choice-0")
            waitFor("the question to close") { !exists("ladder-question") }
            tap("menu"); snap("6-landscape-menu"); back()
            // Move the bottom rung up one by dragging it, then climb to the end.
            val rise = box("rung-1").center.y - box("rung-0").center.y
            tap("rung-0") { it.performTouchInput { down(center); repeat(8) { moveBy(androidx.compose.ui.geometry.Offset(0f, rise / 7)) }; up() } }
            settle(600)
            assertTrue("the first pair is on the bottom rung: ${desc("rung-0")}", desc("rung-0").contains(p.word(first(0))))
            tap("climb"); settle()
            waitFor("the results card, sideways") { exists("finish") }
            Thread.sleep(800)
            snap("7-landscape-results")
            tap("close-finish"); tap("ask-reminder-no")
            snap("8-landscape-finished")
            turn(portrait = true)
            waitFor("the finished game, upright") { exists("see-results") }
            snap("9-portrait-finished")
            tap("see-results")
            Thread.sleep(800)
            snap("10-portrait-results")
        } finally { letItTurnFreely() }
    }

    /** A picture puzzle and the pages both ways round, for the screenshots. */
    @Test fun tabletPicturesAndPages() {
        assumeTrue("tablet only", isTablet)
        launch()
        try {
            turn(portrait = false)
            snap("11-landscape-pictures")
            tap("menu"); tap("menu-how"); snap("12-landscape-how-to"); tap("back")
            turn(portrait = true)
            snap("13-portrait-pictures")
            tap("menu"); tap("menu-past"); snap("14-portrait-past"); tap("back")
        } finally { letItTurnFreely() }
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch rungsNarrow) gets the phone layout, and plays. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch("rungsDay" to hitsDay.toString(), "rungsNarrow" to "507")
        try {
            turn(portrait = true)
            snap("15-split-half")
            val p = Game.daily(hitsDay).puzzle
            val (a, b) = p.pairs[p.order[0]]
            val density = instrumentation.targetContext.resources.displayMetrics.density
            assertEquals("the phone's tiles", 52f, box(word(p, a)).height / density, 1.5f)
            tap(word(p, a)); tap(word(p, b))
            assertTrue("the pair is on the bottom rung", desc("rung-0").contains(p.word(a)))
        } finally { letItTurnFreely() }
    }

    /**
     * A real keyboard to Android: a USB one made by the system's `uinput` tool, so the device's configuration changes the
     * way it does when someone connects or removes one. Closing it is pulling it out. (From Word Boxing's tap test.)
     */
    private class PluggedKeyboard : AutoCloseable {
        private val ends = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommandRw("uinput -")
        private val out = ParcelFileDescriptor.AutoCloseOutputStream(ends[1])

        init {
            // 100 = the kinds of event it sends (1: keys); 101 = its keys: letters, Return, Tab, Delete, space, Escape, the arrows.
            // No OK key: with one, Android takes the arrows for a direction pad and doesn't count this as a keyboard.
            val keys = (16..25) + (30..38) + (44..50) + listOf(ESCAPE, TAB, RETURN, 14, 57, 103, 105, RIGHT, 108)
            send("""{"id":1,"command":"register","name":"Rungs test keyboard","vid":6353,"pid":11538,"bus":"usb",
                "configuration":[{"type":100,"data":[1]},{"type":101,"data":$keys}]}""")
        }

        private fun send(json: String) { out.write((json + "\n").toByteArray()); out.flush() }
        fun press(k: Int) = send("""{"id":1,"command":"inject","events":[1,$k,1,0,0,0,1,$k,0,0,0,0]}""")
        override fun close() { out.close(); ends[0].close() }

        companion object { const val RETURN = 28; const val TAB = 15; const val ESCAPE = 1; const val RIGHT = 106; const val H = 35 }
    }

    private fun keyboardAttached(): Boolean {
        var kind = 0
        scenario.onActivity { kind = it.resources.configuration.keyboard }
        return kind == Configuration.KEYBOARD_QWERTY
    }

    private fun plugIn(): PluggedKeyboard {
        val k = PluggedKeyboard()
        val end = System.currentTimeMillis() + 8000
        while (!keyboardAttached()) {
            if (System.currentTimeMillis() > end) { k.close(); fail("Android never saw the keyboard. It has: " +
                InputDevice.getDeviceIds().toList().mapNotNull { InputDevice.getDevice(it) }.joinToString { "${it.name} (type ${it.keyboardType})" }) }
            Thread.sleep(100)
        }
        Thread.sleep(1000); compose.waitForIdle()
        return k
    }

    private fun PluggedKeyboard.pullOut() {
        close()
        waitFor("Android to see the keyboard go") { !keyboardAttached() }
        Thread.sleep(1000); compose.waitForIdle()
    }

    /** A finger on the glass: Compose's own test taps never put Android in touch mode, which is what eats a key. */
    private fun touch(tag: String) {
        val at = node(tag).fetchSemanticsNode().boundsInWindow.center
        val t = android.os.SystemClock.uptimeMillis()
        for ((i, action) in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP).withIndex()) {
            val e = MotionEvent.obtain(t, t + i * 60, action, at.x, at.y, 0)
            e.source = InputDevice.SOURCE_TOUCHSCREEN
            instrumentation.sendPointerSync(e); e.recycle()
        }
        compose.waitForIdle()
    }

    /** Connecting or removing a keyboard mid-game keeps the ladder, the picked word and the outline, and so does practice. */
    @Test fun keyboardPluggedInMidGameKeepsIt() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch("rungsDay" to hitsDay.toString())
        assertTrue("no keyboard to begin with, so connecting one is a change", !keyboardAttached())
        val p = Game.daily(hitsDay).puzzle
        val (a, b) = p.pairs[p.order[0]]
        val picked = word(p, p.pairs[p.order[1]][0])
        tap(word(p, a)); tap(word(p, b)); tap(picked)
        val rung = desc("rung-0")
        val keyboard = plugIn()
        assertEquals("connecting a keyboard keeps the ladder", rung, desc("rung-0"))
        assertTrue("and the picked word", isPicked(picked))
        keyboard.press(PluggedKeyboard.H)
        waitFor("the keyboard's H to outline HOMER") { isOutlined("word-HOMER") }
        keyboard.pullOut()
        assertEquals("removing the keyboard keeps the ladder", rung, desc("rung-0"))
        assertTrue("and the picked word", isPicked(picked))
        assertTrue("and the outline", isOutlined("word-HOMER"))
    }

    /**
     * Touch the board, then press a key on the keyboard: the first press counts, also when Tab had moved the focus to a
     * button before the touch. Escape closes the results.
     */
    @Test fun firstKeyWorksRightAfterATouch() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch("rungsDay" to hitsDay.toString())
        val game = Game.daily(hitsDay)
        val p = game.puzzle
        val first = word(p, game.dealt[0])
        val keyboard = plugIn()
        try {
            touch(word(p, game.dealt[7]))
            waitFor("the touch to pick a word") { isPicked(word(p, game.dealt[7])) }
            touch(word(p, game.dealt[7]))
            waitFor("the second touch to put it down") { !isPicked(word(p, game.dealt[7])) }
            keyboard.press(PluggedKeyboard.RIGHT)
            waitFor("the first arrow after a touch to outline the first word", 6000) { isOutlined(first) }
            keyboard.press(PluggedKeyboard.TAB); settle(400)
            touch(word(p, game.dealt[7])); touch(word(p, game.dealt[7]))
            waitFor("the touches to put the outline away") { !isOutlined(first) && !isPicked(word(p, game.dealt[7])) }
            keyboard.press(PluggedKeyboard.RIGHT)
            waitFor("the first arrow after Tab and a touch to outline the first word", 6000) { isOutlined(first) }
            stack(p, p.order)
            keyboard.press(PluggedKeyboard.TAB); settle(400)
            val flipped = desc("rung-3")
            touch("rung-3")
            waitFor("the touch to flip the top rung") { desc("rung-3") != flipped }
            keyboard.press(PluggedKeyboard.RETURN)
            waitFor("the first Return after a touch to climb, and the results", 15000) { exists("finish") }
            settle(600)
            keyboard.press(PluggedKeyboard.ESCAPE)
            waitFor("Escape to close the results", 6000) { !exists("finish") }
        } finally { keyboard.pullOut(); instrumentation.setInTouchMode(true) }
    }

    /** A hardware keyboard (a tablet's, mostly, but any phone can have one) plays a whole game: every key, sent for real. */
    @Test fun hardwareKeyboardPlays() {
        launch("rungsDay" to hitsDay.toString())
        fun key(code: Int) {
            instrumentation.sendKeyDownUpSync(code)
            compose.waitForIdle()
        }
        fun shifted(code: Int) {
            val t = android.os.SystemClock.uptimeMillis()
            for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP))
                instrumentation.sendKeySync(KeyEvent(t, t, action, code, 0, KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON))
            compose.waitForIdle()
        }
        key(KeyEvent.KEYCODE_H)
        waitFor("H to outline HOMER") { isOutlined("word-HOMER") }
        assertTrue("a letter picks nothing", !isPicked("word-HOMER"))
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to pick HOMER") { isPicked("word-HOMER") }
        key(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to put HOMER down") { !isPicked("word-HOMER") }
        key(KeyEvent.KEYCODE_SPACE)
        waitFor("Space to pick HOMER again") { isPicked("word-HOMER") }
        key(KeyEvent.KEYCODE_B)
        waitFor("B to outline BED") { isOutlined("word-BED") }
        snap("16-keyboard")
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to put HOMER and BED on the ladder") { exists("rung-0") }
        key(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to take them apart") { !exists("rung-0") }

        // The arrows go round the words and onto the ladder.
        val dealt = Game.daily(hitsDay).let { g -> g.dealt.map { "word-${g.puzzle.word(it)}" } }
        tap(dealt[7]); tap(dealt[7])                 // a touch puts the outline away
        key(KeyEvent.KEYCODE_DPAD_RIGHT)
        waitFor("the first arrow to outline the first word") { isOutlined(dealt[0]) }
        key(KeyEvent.KEYCODE_DPAD_RIGHT); key(KeyEvent.KEYCODE_DPAD_DOWN)
        waitFor("Right then Down to reach the sixth word") { isOutlined(dealt[5]) }

        // Two pairs in the wrong order, then Shift and an arrow swaps them.
        for ((a, b) in listOf(KeyEvent.KEYCODE_D to KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S to KeyEvent.KEYCODE_B)) {
            key(a)
            while (b == KeyEvent.KEYCODE_B && !isOutlined("word-SINGLE")) key(a)      // SINGLE and SIMPSON both start with S
            key(KeyEvent.KEYCODE_ENTER); key(b); key(KeyEvent.KEYCODE_ENTER)
        }
        waitFor("two pairs on the ladder") { desc("rung-1").contains("SINGLE") }
        while (!isOutlined("rung-0")) key(KeyEvent.KEYCODE_DPAD_UP)
        key(KeyEvent.KEYCODE_SPACE)
        waitFor("Space to flip the rung") { desc("rung-0").endsWith("AGENT DOUBLE") }
        shifted(KeyEvent.KEYCODE_DPAD_UP)
        waitFor("Shift and Up to move the rung up") { desc("rung-1").contains("DOUBLE") && isOutlined("rung-1") }

        // The last pairs, then Enter climbs.
        key(KeyEvent.KEYCODE_H); key(KeyEvent.KEYCODE_ENTER); key(KeyEvent.KEYCODE_S); key(KeyEvent.KEYCODE_ENTER)
        waitFor("the last pair to stack itself") { exists("rung-3") }
        settle(600)
        while (!isOutlined("rung-2")) key(if (isOutlined("rung-3")) KeyEvent.KEYCODE_DPAD_DOWN else KeyEvent.KEYCODE_DPAD_UP)
        shifted(KeyEvent.KEYCODE_DPAD_UP)
        waitFor("HOMER SIMPSON on top") { desc("rung-3").contains("HOMER") }
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to climb, and the results", 15000) { exists("finish") }
    }

    @Test fun everyControlDoesSomething() {
        launch()
        val p = Game.daily(day).puzzle
        check(p.pairs.size == Rungs.RUNG_COUNT)

        // The hint: a tap explains it; holding until the ring fills shows it.
        tap("hint")
        tap("hint") { it.performTouchInput { longClick(durationMillis = 1200) } }

        // A wrong pair: tap a word twice to pick it up and put it down, pair two strangers, flip that rung, then reset.
        val (a0, _) = p.pairs[p.order[0]]
        val (b0, _) = p.pairs[p.order[1]]
        tap(word(p, a0)); tap(word(p, a0))
        tap(word(p, a0)); tap(word(p, b0))
        tap("rung-0")
        tap("reset")

        // Every pair right but upside down: the climb says the pairs hold, and asks for the hidden ladder.
        stack(p, p.order.reversed())
        tap("climb"); settle()
        waitFor("the ladder question") { exists("ladder-question") }
        back()
        waitFor("the question to close") { !exists("ladder-question") }
        tap("name-ladder")
        tap("choice-1")
        tap("choice-0")
        waitFor("the question to close") { !exists("ladder-question") }

        // Start over and climb it the right way up.
        tap("reset")
        solve(p)

        // The results sheet. Putting it away asks about the reminder, once, after the first win.
        tap("finish-leaderboard")
        tap("share")
        tap("close-finish")
        tap("ask-reminder-no")
        tap("see-results")
        tap("reminder-switch")
        tap("reminder-switch")
        tap("finish-streak")
        tap("back")

        // The top bar and the menu.
        tap("leaderboards")
        tap("menu"); tap("menu-how"); tap("back")
        tap("menu"); tap("menu-stats"); tap("back")
        tap("menu"); tap("menu-leaderboards")
        tap("menu"); tap("menu-achievements")
        tap("menu"); tap("menu-haptics"); tap("menu-haptics"); back()
        tap("menu"); tap("menu-reminder"); tap("reminder-toggle")
        tap("reminder-time"); tap("time-ok"); tap("reminder-toggle"); tap("reminder-done")
        tap("menu"); tap("menu-about"); tap("link-web"); tap("link-shelf"); tap("link-privacy"); tap("back")

        // Past climbs: another month, then an earlier day as practice.
        tap("menu"); tap("menu-past")
        tap("past-prev"); tap("past-next"); tap("past-prev")
        tap("day-2026-11-15"); tap("start-practice")
        waitFor("practice") { exists("back-to-today") }
        tap("back-to-today")

        // The practice ladder from the tutorial, solved, then on to today's.
        tap("menu"); tap("menu-tutorial")
        waitFor("the practice ladder") { exists("back-to-today") }
        solve(Game.tutorial(day).puzzle)
        tap("close-finish")
        tap("play-today")
        waitFor("today's board") { !exists("back-to-today") }

        val missed = seen - tapped - alternatives.keys
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** The test must catch a control that does nothing: with the menu button broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch("rungsBreak" to "menu")
        settle()
        try {
            tap("menu")
        } catch (e: AssertionError) {
            assertTrue(e.message!!, e.message!!.contains("Tapping menu changed nothing"))
            return
        }
        fail("The broken menu button wasn't caught. What changed:\n$lastChange")
    }

    /** First launch: the intro cards, then straight to today's puzzle. */
    @Test fun firstLaunchSkip() {
        scenario = ActivityScenario.launch(intent())
        compose.waitForIdle()
        tap("tutorial-next")
        tap("tutorial-skip")
        waitFor("the board") { exists("climb") && !exists("back-to-today") }
    }

    /** First launch: the intro cards, then the hands-on practice ladder. */
    @Test fun firstLaunchPractice() {
        scenario = ActivityScenario.launch(intent())
        compose.waitForIdle()
        tap("tutorial-next"); tap("tutorial-next"); tap("tutorial-next")
        waitFor("the practice ladder") { exists("back-to-today") }
    }

    /** The test day's puzzle is pictures: holding one shows it big until the finger lifts, and the hold doesn't pick it. */
    @Test fun holdingAPictureShowsItBig() {
        launch()
        val p = Game.daily(day).puzzle
        val id = p.items.first { p.isPicture(it.id) }.id
        val tile = node(word(p, id))
        // The hold is timed on the test's clock, which only moves when told to while a finger is down.
        compose.mainClock.autoAdvance = false
        tile.performTouchInput { down(center) }
        compose.mainClock.advanceTimeBy(700)
        waitFor("the picture to show big", 3000) { exists("peek") }
        tile.performTouchInput { up() }
        compose.mainClock.autoAdvance = true
        waitFor("the big picture to go", 3000) { !exists("peek") }
        settle(600)
        val picked = compose.onNode(hasTestTag(word(p, id)), useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected)
        assertTrue("holding a picture mustn't pick it", picked != true)
        // A quick tap still picks it.
        tap(word(p, id))
        assertTrue("a tap picks the picture", compose.onNode(hasTestTag(word(p, id)), useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true)
    }

    /** gameshelf-rungs://today from the Game Shelf app brings back today's board, from any screen. */
    @Test fun todayLinkOpensTheBoard() {
        launch()
        tap("menu"); tap("menu-stats")
        scenario.onActivity { it.onNewIntent(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("gameshelf-rungs://today"))) }
        waitFor("today's board") { exists("climb") && !exists("stats-page") }
    }
}
