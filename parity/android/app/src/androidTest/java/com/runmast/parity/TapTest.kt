package com.runmast.parity

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Build
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Surface
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.printToString
import androidx.compose.ui.test.swipe
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.intent.Intents
import androidx.test.espresso.intent.Intents.intending
import androidx.test.espresso.intent.matcher.IntentMatchers.isInternal
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import com.runmast.parity.engine.Daily
import com.runmast.parity.engine.DayKey
import com.runmast.parity.engine.Lessons
import com.runmast.parity.engine.Parity
import com.runmast.parity.engine.Rules
import com.runmast.parity.engine.Swap
import com.runmast.parity.engine.Tables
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
 * The tap test (servicehouse phone-apps.md section 3): taps every control in Parity and fails on any tap that changes nothing.
 * A tap "changes something" when the screen's semantics tree changes or the app sends something out (share, links), which the
 * test catches instead of opening. At the end, every tappable control the test ever saw must have been tapped.
 *
 * Runs on the parity-test emulator, one test at a time, through ServiceHouse's `android.py tap-test parity`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    private val day = DayKey(2026, 12, 9)
    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Buttons that are alternatives to each other: one run can only take one path through the dialog. */
    private val alternatives = mapOf("ask-reminder-yes" to "ask-reminder-no")

    private fun launch(skipLessons: Boolean = true, vararg extra: Pair<String, String>, at: DayKey = day, reset: Boolean = true) {
        val i = Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("parityDay", at.toString()).putExtra("parityReset", reset).putExtra("parityNoGames", true)
            .putExtra("paritySkipLessons", skipLessons)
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

    /** The nine tiles count as one control for coverage. */
    private fun group(tag: String) = if (tag.startsWith("tile-")) "tile" else tag

    private fun snapshot(): String {
        compose.onAllNodes(tagged.and(tappable), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)
            .forEach { seen += group(it.config[SemanticsProperties.TestTag]) }
        return compose.onAllNodes(isRoot(), useUnmergedTree = true).printToString(Int.MAX_VALUE)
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

    private fun node(tag: String): SemanticsNodeInteraction = compose.onNode(hasTestTag(tag), useUnmergedTree = true)

    private fun text(tag: String) =
        node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") { it.text } ?: ""

    private fun desc(tag: String) =
        node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ") ?: ""

    /** Taps a control and fails if nothing changed within 8 seconds. */
    private fun tap(tag: String, action: (SemanticsNodeInteraction) -> Unit = { it.performClick() }) {
        waitFor("$tag to appear") { exists(tag) }
        // A control below the fold of a scrolling sheet is out of reach until scrolled to, for a finger and for the test.
        try { node(tag).performScrollTo() } catch (_: AssertionError) { } catch (_: IllegalStateException) { }
        compose.waitForIdle()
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

    /** Plays one move by tapping the tile, then the tile it trades with. */
    private fun play(board: List<Int>, m: Swap): List<Int> {
        tap("tile-${board[m.a]}"); tap("tile-${board[m.b]}")
        return m.applied(board)
    }

    // Tablets: `android.py tap-test parity --tablet` passes tablet=1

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

    private fun stopTurning() {
        InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)
    }

    private fun bounds(tag: String) = node(tag).fetchSemanticsNode().boundsInRoot
    private fun isSelected(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true
    private fun pathState() = node("path").fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription) ?: ""

    /** Everything a turn must keep: which board, where every tile is, the picked tile, and the moves made and left. */
    private fun boardState() = (listOf(text("chip"), text("distance"), pathState()) +
        (1..9).map { desc("tile-$it") + if (isSelected("tile-$it")) " picked" else "" }).joinToString(" | ")

    /**
     * A tablet turns mid-game: the level, the board, the picked tile and the move count are kept, the game plays on sideways
     * to its end, and the result shows sideways and upright. Skipped on phones, which stay upright.
     */
    @Test fun tabletTurnsMidGame() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch(true, "parityLevel" to "easy")
        waitFor("today's board") { exists("tile-1") }
        try {
            turn(portrait = true)
            snap("1-portrait")
            val table = Tables.get(Rules.easy)
            var b = Daily.deal(day, Rules.easy, table).board
            repeat(2) { b = play(b, table.bestMove(b)!!) }
            tap("tile-${b[table.bestMove(b)!!.a]}")
            val before = boardState()
            assertTrue("two moves made and a tile picked: $before", before.contains("Move 2 of 2") && before.contains("picked"))
            snap("2-portrait-midgame")

            turn(portrait = false)
            snap("3-landscape-midgame")
            assertEquals("the board, the picked tile and the move count are kept through the turn", before, boardState())
            assertTrue("sideways, the buttons sit beside the board", bounds("hint").left >= bounds("board").right)
            assertTrue("and so does the number", bounds("distance").left >= bounds("board").right)

            tap("menu"); snap("4-landscape-menu"); tap("back")
            tap("tile-${b[table.bestMove(b)!!.a]}")   // put it down again
            while (b != Parity.goal) b = play(b, table.bestMove(b)!!)
            waitFor("the result, sideways", 10000) { exists("finish") }
            Thread.sleep(800)
            snap("5-landscape-result")
            tap("close-finish")
            tap("ask-reminder-no")
            Thread.sleep(800)   // the question fades out
            snap("6-landscape-finished")

            turn(portrait = true)
            waitFor("the finished board, upright") { exists("see-results") }
            assertTrue("upright, the buttons are under the board", bounds("see-results").top >= bounds("board").bottom)
            snap("7-portrait-finished")
            tap("see-results")
            Thread.sleep(800)
            snap("8-portrait-result")
            tap("close-finish")
            tap("menu"); tap("menu-how")
            snap("11-portrait-howto")
        } finally { stopTurning() }
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch parityNarrow) gets the phone layout, and plays. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch(true, "parityLevel" to "easy", "parityNarrow" to "507")
        waitFor("today's board") { exists("tile-1") }
        try {
            turn(portrait = true)
            snap("9-split-half")
            assertTrue("the phone layout: the buttons under the board", bounds("hint").top >= bounds("board").bottom)
            var width = 0f
            scenario.onActivity { width = 507 * it.resources.displayMetrics.density }
            assertTrue("the board fits the narrow window", bounds("board").width <= width)
            val table = Tables.get(Rules.easy)
            val b = Daily.deal(day, Rules.easy, table).board
            play(b, table.bestMove(b)!!)
            assertTrue("the move counts", pathState().startsWith("Move 1 of 1"))
        } finally { stopTurning() }
    }

    private fun key(code: Int, meta: Int = 0) {
        val now = SystemClock.uptimeMillis()
        val inst = InstrumentationRegistry.getInstrumentation()
        inst.sendKeySync(KeyEvent(now, now, KeyEvent.ACTION_DOWN, code, 0, meta))
        inst.sendKeySync(KeyEvent(now, now, KeyEvent.ACTION_UP, code, 0, meta))
        compose.waitForIdle()
    }

    /** A touch the way the screen sends it, through Android itself: Compose's own test clicks skip Android's "touch mode". */
    private fun touch(tag: String) {
        val b = bounds(tag)
        val inst = InstrumentationRegistry.getInstrumentation()
        val down = SystemClock.uptimeMillis()
        for ((what, at) in listOf(MotionEvent.ACTION_DOWN to down, MotionEvent.ACTION_UP to down + 60)) {
            val e = MotionEvent.obtain(down, at, what, b.center.x, b.center.y, 0)
            inst.sendPointerSync(e); e.recycle()
        }
        compose.waitForIdle()
    }

    /**
     * A hardware keyboard (a tablet's, mostly, but any phone can have one): the arrows move around the board, Enter or Space
     * picks a tile up and swaps it, Z takes the move back and Shift and Z plays it again. It starts with
     * touches, because Android can use up the first key after one (MainActivity.holdKeyFocus).
     */
    @Test fun hardwareKeyboard() {
        launch(true, "parityLevel" to "easy")
        waitFor("today's board") { exists("tile-1") }
        val table = Tables.get(Rules.easy)
        val b = Daily.deal(day, Rules.easy, table).board
        val m = table.bestMove(b)!!
        fun go(from: Int, to: Int) {
            repeat(maxOf(0, to / 3 - from / 3)) { key(KeyEvent.KEYCODE_DPAD_DOWN) }
            repeat(maxOf(0, from / 3 - to / 3)) { key(KeyEvent.KEYCODE_DPAD_UP) }
            repeat(maxOf(0, to % 3 - from % 3)) { key(KeyEvent.KEYCODE_DPAD_RIGHT) }
            repeat(maxOf(0, from % 3 - to % 3)) { key(KeyEvent.KEYCODE_DPAD_LEFT) }
        }
        // Right after a touch, the first Enter counts: it shows the place, on the picked-up tile, so the second puts it down.
        // The second time round, Tab had moved the focus to a button before the touch.
        for (tabFirst in listOf(false, true)) {
            if (tabFirst) key(KeyEvent.KEYCODE_TAB)
            touch("tile-${b[m.a]}")
            waitFor("a touch to pick up the ${b[m.a]}") { isSelected("tile-${b[m.a]}") }
            key(KeyEvent.KEYCODE_ENTER); key(KeyEvent.KEYCODE_ENTER)
            waitFor("two Enters right after a touch to put it down (Tab first: $tabFirst)") { !isSelected("tile-${b[m.a]}") }
        }
        touch("tile-${b[m.a]}"); touch("tile-${b[m.a]}")   // picked up and put down again: the arrows start in the center
        waitFor("two touches to put it down") { !isSelected("tile-${b[m.a]}") }
        key(KeyEvent.KEYCODE_DPAD_UP)   // the first arrow shows the place, in the center
        go(4, m.a)
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to pick up the ${b[m.a]}") { isSelected("tile-${b[m.a]}") }
        go(m.a, m.b)
        snap("10-keyboard")
        key(KeyEvent.KEYCODE_SPACE)
        waitFor("Space to swap it") { pathState().startsWith("Move 1 of 1") }
        assertTrue("the tile moved", desc("tile-${b[m.a]}").contains("row ${m.b / 3 + 1} column ${m.b % 3 + 1}"))
        key(KeyEvent.KEYCODE_Z)
        waitFor("Z to take the move back") { pathState().startsWith("Move 0 of 1") }
        key(KeyEvent.KEYCODE_Z, KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON)
        waitFor("Shift and Z to play it again") { pathState().startsWith("Move 1 of 1") }
        key(KeyEvent.KEYCODE_Z, KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON)
        waitFor("Control and Z to take it back") { pathState().startsWith("Move 0 of 1") }
    }

    /**
     * A real keyboard to Android, as in Word Boxing's tap test: a USB one made by the system's `uinput` tool, so the device's
     * configuration changes the way it does when someone connects or removes one. Closing it is pulling it out.
     * No OK key: with one, Android takes the arrows for a direction pad and doesn't count this as a keyboard.
     */
    private class PluggedKeyboard : AutoCloseable {
        private val ends = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommandRw("uinput -")
        private val out = ParcelFileDescriptor.AutoCloseOutputStream(ends[1])
        init {
            val keys = listOf(1, 14, 57, 103, 105, 106, 108, 28) + (16..25) + (30..38) + (44..50)
            out.write("""{"id":1,"command":"register","name":"Parity test keyboard","vid":6353,"pid":11538,"bus":"usb",
                "configuration":[{"type":100,"data":[1]},{"type":101,"data":$keys}]}
""".toByteArray())
            out.flush()
        }
        override fun close() { out.close(); ends[0].close() }
    }

    /** Connecting or removing a keyboard mid-game doesn't restart the screen: the picked-up tile stays picked up. */
    @Test fun keyboardPluggedInKeepsTheGame() {
        assumeTrue("needs Android 12's shell", Build.VERSION.SDK_INT >= 31)
        launch(true, "parityLevel" to "easy")
        waitFor("today's board") { exists("tile-1") }
        fun attached(): Boolean {
            var kind = 0
            scenario.onActivity { kind = it.resources.configuration.keyboard }
            return kind == Configuration.KEYBOARD_QWERTY
        }
        assertTrue("no keyboard to begin with, so connecting one is a change", !attached())
        tap("tile-1")
        assertTrue("the 1 is picked up", isSelected("tile-1"))
        PluggedKeyboard().use {
            waitFor("Android to see the keyboard") { attached() }
            Thread.sleep(1000); compose.waitForIdle()
            assertTrue("still picked up with a keyboard connected", isSelected("tile-1"))
        }
        waitFor("Android to see the keyboard go") { !attached() }
        Thread.sleep(1000); compose.waitForIdle()
        assertTrue("still picked up with the keyboard gone", isSelected("tile-1"))
    }

    // The tests

    @Test fun everyControlDoesSomething() {
        launch(true, "parityLevel" to "easy")
        waitFor("today's board") { exists("tile-1") }
        val table = Tables.get(Rules.easy)
        var board = Daily.deal(day, Rules.easy, table).board

        // Before a move: undo, redo and best each say why there's nothing to do; Show me, tapped, says to hold it.
        tap("undo"); tap("redo"); tap("path-best"); tap("show-me"); tap("hint")

        // One move by dragging a tile onto the one it trades with, then two by tapping.
        val first = table.bestMove(board)!!
        val to = node("tile-${board[first.b]}").fetchSemanticsNode().boundsInRoot.center
        tap("tile-${board[first.a]}") { n ->
            val from = n.fetchSemanticsNode().boundsInRoot.center
            n.performTouchInput { swipe(center, center + (to - from), durationMillis = 600) }
        }
        val dragged = board[first.a]
        board = first.applied(board)
        waitFor("the drag to move the $dragged") { desc("tile-$dragged").contains("row ${first.b / 3 + 1} column ${first.b % 3 + 1}") }
        repeat(2) { board = play(board, table.bestMove(board)!!) }

        // Your path: tap its start to go back, redo one step, then jump to the best point (three moves in).
        tap("path") { it.performTouchInput { click(centerLeft) } }
        tap("redo")
        tap("path-best")

        // Solve it.
        while (board != Parity.goal) board = play(board, table.bestMove(board)!!)
        waitFor("the result", 10000) { exists("finish") }

        // Putting the result away asks about the reminder, once, after the first daily win.
        tap("close-finish")
        tap("ask-reminder-no")
        tap("see-results")
        if (exists("finish-leaderboard")) tap("finish-leaderboard")  // shown only once Play Games is set up
        tap("reminder-switch"); tap("reminder-switch")
        tap("share")
        tap("finish-next")

        // A free board: hold Show me to play part of the answer, then let go.
        waitFor("a free board") { exists("play-today") }
        tap("show-me") { it.performTouchInput { longClick(durationMillis = 2500) } }
        waitFor("the playback to stop") { text("message").startsWith("Stopped") }
        tap("play-today")
        tap("next-board")

        // The menu.
        tap("menu")
        tap("level-starter"); tap("level-hard"); tap("level-easy")
        tap("free-less"); tap("free-more")
        tap("play-free")
        tap("menu"); tap("play-daily")
        tap("menu"); tap("menu-stats"); tap("back")
        tap("menu-leaderboards"); tap("menu-achievements")
        tap("haptics-toggle"); tap("haptics-toggle")
        tap("menu-reminder"); tap("reminder-time"); tap("time-ok"); tap("menu-reminder")
        tap("menu-about"); tap("link-web"); tap("link-shelf"); tap("link-privacy"); tap("back")
        tap("menu-how"); tap("play-lessons")
        waitFor("the first lesson") { exists("lesson-title") }
        tap("hint"); tap("lesson-skip")
        tap("menu"); tap("back")

        val missed = seen - tapped - alternatives.keys
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** The test must catch a control that does nothing: with the menu button broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch(true, "parityBreak" to "menu")
        waitFor("the board") { exists("tile-1") }
        try {
            tap("menu")
        } catch (e: AssertionError) {
            assertTrue(e.message!!, e.message!!.contains("Tapping menu changed nothing"))
            return
        }
        fail("The broken menu button wasn't caught")
    }

    /** First launch: the three lessons, played by tapping, then the first Starter board. */
    @Test fun firstLaunchLessons() {
        launch(false)
        for (l in Lessons.all) {
            waitFor("the lesson \"${l.title}\"", 10000) { exists("lesson-title") && text("lesson-title") == l.title }
            var b = l.board
            for (s in l.steps) {
                val (a, c) = s.move
                tap("tile-${b[a]}"); tap("tile-${b[c]}")
                b = b.toMutableList().also { val x = it[a]; it[a] = it[c]; it[c] = x }
            }
        }
        waitFor("the first practice board", 15000) { exists("chip") && text("chip").startsWith("PRACTICE") }
    }
    // Play's phone screenshots

    /** Saves the screen as files/shots/NAME.png in the app's own storage (pulled with run-as). */
    private fun shot(name: String) {
        compose.waitForIdle(); Thread.sleep(800); compose.waitForIdle()
        val ins = InstrumentationRegistry.getInstrumentation()
        val dir = File(ins.targetContext.filesDir, "shots").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { ins.uiAutomation.takeScreenshot().compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** A move that takes you one step further from home: the kind of slip a person makes. */
    private fun slip(board: List<Int>, table: com.runmast.parity.engine.Table): Swap =
        Parity.legalSwaps(board, Rules.easy).firstOrNull { table.distance(it.applied(board)) > table.distance(board) }
            ?: table.bestMove(board)!!

    private fun closeIfAsked(vararg tags: String) {
        Thread.sleep(600); compose.waitForIdle()
        for (t in tags) if (exists(t)) tap(t)
    }

    /**
     * Not part of the tap test: makes the five store screenshots, and is skipped unless the run passes `-e storeShots 1`.
     * Plays the six days before [day] first (one slip on most of them), so stats and the streak look like a real week.
     */
    @Test fun storeShots() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("storeShots") != null)
        val table = Tables.get(Rules.easy)
        for (back in 6 downTo 1) {
            val d = day.adding(-back)
            launch(true, "parityLevel" to "easy", at = d, reset = back == 6)
            waitFor("the board for $d") { exists("tile-1") }
            var b = Daily.deal(d, Rules.easy, table).board
            if (back % 3 != 0) b = play(b, slip(b, table))
            while (b != Parity.goal) b = play(b, table.bestMove(b)!!)
            waitFor("the result for $d", 10000) { exists("finish") }
            scenario.close()
        }

        launch(true, "parityLevel" to "easy", reset = false)
        waitFor("today's board") { exists("tile-1") }
        var b = Daily.deal(day, Rules.easy, table).board
        b = play(b, slip(b, table))
        repeat(2) { b = play(b, table.bestMove(b)!!) }
        shot("1-board")
        while (b != Parity.goal) b = play(b, table.bestMove(b)!!)
        waitFor("the result", 10000) { exists("finish") }
        shot("2-finish")

        tap("close-finish")
        closeIfAsked("ask-reminder-no", "suggest-no")
        tap("menu"); tap("menu-stats")
        shot("5-stats")
        tap("back")
        tap("menu-how")
        shot("4-howto")
        tap("play-lessons")
        waitFor("the first lesson") { exists("lesson-title") }
        val first = Lessons.all.first()
        tap("tile-${first.board[first.steps.first().move.first]}")
        shot("3-lesson")
    }
}
