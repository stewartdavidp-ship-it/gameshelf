package com.runmast.gameshelf

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Vibrator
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
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.printToString
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.intent.Intents
import androidx.test.espresso.intent.Intents.intended
import androidx.test.espresso.intent.Intents.intending
import androidx.test.espresso.intent.matcher.IntentMatchers.hasAction
import androidx.test.espresso.intent.matcher.IntentMatchers.hasData
import androidx.test.espresso.intent.matcher.IntentMatchers.isInternal
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import org.hamcrest.Matchers.allOf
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
 * The tap test: taps every control in Game Shelf and fails on any tap that changes nothing, the way app/ios TapTest.swift
 * does on the iPhone. A tap "changes something" when the screen's semantics tree changes or the app sends something out
 * (share, links, mail), which the test catches instead of opening. At the end, every enabled control the test ever saw must
 * have been tapped. Made-up results from the five games (gsFixtures) stand in for the games' apps.
 *
 * Runs on the gameshelf-test emulator, one test at a time, through ServiceHouse's `android.py tap-test gameshelf`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    private val day = "2026-12-09"
    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Buttons that are alternatives to another one tapped: one run takes one path through each dialog. */
    private val alternatives = setOf("reminder-yes", "time-cancel", "name-keep", "name-change", "empty-discover")

    private fun launch(vararg extra: Pair<String, String>, noOpen: Boolean = true) {
        val i = Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
            .putExtra("gsDay", day).putExtra("gsReset", true).putExtra("gsFixtures", true).putExtra("gsNoGames", true)
            .putExtra("gsNoOpen", noOpen).putExtra("gsOffline", true)
            .putExtra("gsPaste", "Wordle 1,634 3/6\n\n⬛🟨⬛⬛🟩\n🟩🟩🟩🟩🟩")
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
    private val tappable = SemanticsMatcher("can be tapped") {
        SemanticsActions.OnClick in it.config && SemanticsProperties.Disabled !in it.config
    }

    /** Controls that come one per game, day or row count as one control each for coverage. */
    private fun group(tag: String): String {
        for (p in listOf("spine-", "card-", "play-", "day-2", "history-", "catalog-", "toggle-", "chip-", "up-", "down-", "remove-", "shelf-add-", "more-like-", "tab-"))
            if (tag.startsWith(p) && tag != "catalog-play" && tag != "catalog-shelf" && tag != "catalog-done") return if (p == "tab-") tag else p
        if (tag.startsWith("result-") && tag != "result-share" && tag != "result-delete") return "result-"
        return tag
    }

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

    /** Waits until nothing on screen has changed for a while (results arriving, a sheet sliding in). */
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
        // A message that's about to fade would count as a change, so send it away first. Its 3-second timer runs on the
        // test's clock, which doesn't move while the test sleeps: tap it (it's tap-to-dismiss). If the tap alone sent it
        // away, the message counts as a control that works; otherwise move the clock past its timer.
        if (exists("toast")) {
            runCatching { node("toast").performClick() }
            compose.waitForIdle()
            if (!exists("toast")) tapped += "toast" else compose.mainClock.advanceTimeBy(3500)
        }
        waitFor("the last message to clear", 6000) { !exists("toast") }
        waitFor("$tag to appear") { exists(tag) }
        runCatching { node(tag).performScrollTo() }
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

    // Tablets: `android.py tap-test gameshelf --tablet` runs this on a Pixel Tablet with tablet=1.
    private val isTablet get() = InstrumentationRegistry.getArguments().getString("tablet") == "1"
    /** The list and the chosen page are side by side: the first game's page shows before anything is tapped. */
    private var twoPanes = false

    /** Call on Today as it opens. */
    private fun checkPanes() {
        twoPanes = exists("detail-slate")
        if (isTablet) assertTrue("a full-screen tablet shows the list beside the game", twoPanes)
    }

    /** Back to the list, where a page covers it; with two panes there's nothing to go back from. */
    private fun back() { if (twoPanes) assertTrue("no back arrow beside the list", !exists("back")) else tap("back") }

    private fun isSelected(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true

    private fun firstTag(prefix: String) = compose.onAllNodes(tagged, useUnmergedTree = true).fetchSemanticsNodes()
        .map { it.config[SemanticsProperties.TestTag] }.first { it.startsWith(prefix) }

    /** Saves a screenshot to the app's files/snaps folder; ServiceHouse's tap test brings them back with the log. */
    private fun snap(name: String) {
        val inst = InstrumentationRegistry.getInstrumentation()
        compose.waitForIdle()
        Thread.sleep(600)
        val bmp = inst.uiAutomation.takeScreenshot() ?: return
        val dir = inst.targetContext.getExternalFilesDir("snaps") ?: return
        dir.mkdirs()
        File(dir, (if (isTablet) "tablet-" else "") + "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** What's really drawn in the right half of the screen. The other checks read the app's description of its screen, which
     *  can be right while the drawing is old (it was: a new choice was marked in the list beside the last game's page). */
    private fun rightHalf(): IntArray {
        compose.waitForIdle()
        Thread.sleep(600)
        val b = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot().copy(Bitmap.Config.ARGB_8888, false)
        val w = b.width / 2; val top = b.height / 20   // not the status bar: its clock changes
        return IntArray(w * (b.height - top)).also { b.getPixels(it, 0, w, b.width - w, top, w, b.height - top) }
    }
    private fun checkRedrawn(what: String, before: IntArray) {
        val now = rightHalf()
        val changed = now.indices.count { it >= before.size || now[it] != before[it] }
        assertTrue("$what is drawn, not only marked in the list ($changed pixels changed)", changed > now.size / 200)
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

    private fun letItTurn() = InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)

    private fun desc(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull() ?: ""

    // The tests

    /** Results from the games arrive with no taps: three of the shelf's eight are played today in the made-up results. */
    @Test fun resultsArrive() {
        launch()
        waitFor("the shelf") { exists("card-slate") }
        settle()
        assertEquals("3 of 8 played today", desc("goal-ring"))
        assertEquals("Slate, played today", desc("spine-slate"))
        assertEquals("Rungs, not played yet", desc("spine-rungs"))
        assertTrue(exists("play-rungs"))
    }

    @Test fun everyControlDoesSomething() {
        launch()
        waitFor("the shelf") { exists("card-slate") }
        settle(3000)
        checkPanes()
        snap("today")

        // Today. The reminder is asked once, after results arrive from a game.
        tap("reminder-no")
        if (twoPanes) tap("spine-parity")   // Slate's page is showing already, so its spine would change nothing
        tap("spine-slate"); back()
        if (twoPanes) tap("card-parity")
        tap("card-slate")
        snap("game")
        tap("detail-shelf"); tap("detail-shelf"); tap("detail-open")
        tap("result-$day-easy"); tap("result-share")
        back()
        tap("play-rungs")
        tap("paste")
        settle()
        tap("share-day")
        tap("card-wordle"); tap("result-$day-"); tap("result-delete"); back()

        // History.
        tap("tab-history")
        tap("month-prev"); tap("month-next")
        tap("day-2026-12-08"); settle(); snap("history-day"); tap("day-share")
        if (twoPanes) assertTrue("nothing to close beside the calendar", !exists("day-done")) else tap("day-done")
        settle()
        tap("history-parity"); back()

        // Discover.
        tap("tab-discover")
        tap("search") { it.performClick(); it.performTextInput("wordle") }
        tap("search-clear")
        tap("chip-NYT Games"); tap("chip-All")
        tap("toggle-wordle"); tap("toggle-wordle")
        if (twoPanes) tap(firstTag("more-like-"))
        tap("catalog-wordle"); settle(); snap("discover-game")
        tap("catalog-play"); tap("catalog-shelf"); tap("catalog-shelf")
        if (twoPanes) assertTrue("nothing to close beside the list", !exists("catalog-done")) else tap("catalog-done")
        settle()

        // More.
        tap("tab-more")
        tap("goal-minus"); tap("goal-plus")
        tap("reminder-toggle"); tap("reminder-time"); tap("time-ok"); tap("reminder-toggle")
        @Suppress("DEPRECATION")
        val vibrates = (InstrumentationRegistry.getInstrumentation().targetContext.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator).hasVibrator()
        assertEquals("the Vibration switch shows only where there's a vibrator", vibrates, exists("haptics-toggle"))
        if (vibrates) { tap("haptics-toggle"); tap("haptics-toggle") }
        tap("more-leaderboards"); tap("more-feedback"); tap("more-privacy")
        tap("more-about"); tap("link-web"); tap("link-privacy"); back()
        tap("more-shelf")
        tap("down-slate"); tap("up-slate"); tap("remove-strands"); tap("remove-slate"); tap("shelf-add-slate")
        tap("shelf-add")
        tap("tab-more")
        tap("more-reset"); tap("reset-cancel")
        tap("more-reset"); tap("reset-confirm")
        tap("tab-today")

        val missed = seen - tapped - alternatives
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** Turning the tablet keeps the chosen game, how far the list is scrolled and what's typed in the search box. */
    @Test fun tabletTurnsWithAGameChosen() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch()
        try {
            turn(portrait = true)
            waitFor("the shelf") { exists("card-slate") }
            settle(3000)
            checkPanes()
            tap("reminder-no")
            val slate = rightHalf()
            tap("card-quotle")
            waitFor("Quotle's page") { exists("detail-quotle") }
            checkRedrawn("Quotle's page", slate)
            snap("1-portrait-today")
            turn(portrait = false)
            assertTrue("Quotle is still chosen sideways", exists("detail-quotle") && isSelected("card-quotle"))
            snap("2-landscape-today")

            tap("tab-history")
            val lastDay = rightHalf()
            tap("day-2026-12-05")
            checkRedrawn("December 5", lastDay)
            snap("3-landscape-history")
            turn(portrait = true)
            assertTrue("the day is still chosen upright", exists("day-view") && isSelected("day-2026-12-05"))
            snap("4-portrait-history")

            // Discover: a game far down the list, then something typed.
            tap("tab-discover")
            compose.onNode(hasTestTag("search"), useUnmergedTree = true).assertExists()
            val inst = InstrumentationRegistry.getInstrumentation()
            repeat(14) { inst.sendKeyDownUpSync(KeyEvent.KEYCODE_DPAD_DOWN); compose.waitForIdle() }
            settle()
            val chosen = compose.onAllNodes(tagged, useUnmergedTree = true).fetchSemanticsNodes()
                .filter { it.config.getOrNull(SemanticsProperties.Selected) == true }.map { it.config[SemanticsProperties.TestTag] }
                .first { it.startsWith("catalog-") }
            assertTrue("the list scrolled to $chosen", !exists("search"))
            snap("5-portrait-discover")
            turn(portrait = false)
            assertTrue("$chosen is still chosen and in view", exists(chosen) && isSelected(chosen))
            assertTrue("the list kept its place", !exists("search"))
            snap("6-landscape-discover")
            tap("tab-discover")   // again: to the top
            tap("search") { it.performClick(); it.performTextInput("nerd") }
            turn(portrait = true)
            assertTrue("what's typed is kept through the turn", exists("search-clear") && exists("catalog-nerdle") && !exists("catalog-wordle"))
            snap("7-portrait-search")

            tap("tab-more")
            assertTrue("the shelf is beside the settings", exists("edit-shelf"))
            snap("8-portrait-more")
            tap("more-reset"); snap("9-portrait-reset"); tap("reset-cancel")
            turn(portrait = false)
            snap("10-landscape-more")
        } finally { letItTurn() }
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch gsNarrow) gets the phone layout: tabs along the
     *  bottom, a page over the list, a day as a sheet. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch("gsNarrow" to "507")
        try {
            turn(portrait = true)
            waitFor("the shelf") { exists("card-slate") }
            settle(3000)
            assertTrue("half a window shows only the list", !exists("detail-slate"))
            snap("11-half-today")
            tap("card-slate")
            assertTrue("its page covers the list, as on a phone", exists("back") && !exists("card-parity"))
            snap("12-half-game")
            tap("back")
            tap("tab-history")
            tap("day-2026-12-08"); settle()
            snap("13-half-day")
            tap("day-done")
        } finally { letItTurn() }
    }

    /** A window with room for one column but not two (680dp) keeps one, centered, and a day is a card in the middle. */
    @Test fun tabletOneColumnWindow() {
        assumeTrue("tablet only", isTablet)
        launch("gsNarrow" to "680")
        try {
            turn(portrait = true)
            waitFor("the shelf") { exists("card-slate") }
            settle(3000)
            assertTrue("one column", !exists("detail-slate"))
            snap("14-column-today")
            tap("tab-history")
            tap("day-2026-12-08"); settle()
            snap("15-column-day")
            tap("day-done")
        } finally { letItTurn() }
    }

    /** A hardware keyboard (a tablet's, mostly, but any phone can have one): the arrows move through the list, Enter opens,
     *  Escape goes back or closes a sheet, and typing in the search box is typing. */
    @Test fun hardwareKeyboardMovesTheList() {
        launch()
        waitFor("the shelf") { exists("card-slate") }
        settle(3000)
        checkPanes()
        if (exists("reminder-no")) tap("reminder-no")
        val inst = InstrumentationRegistry.getInstrumentation()
        fun key(code: Int) { inst.sendKeyDownUpSync(code); compose.waitForIdle() }
        fun ctrl(code: Int) {
            val now = android.os.SystemClock.uptimeMillis()
            for (a in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) inst.sendKeySync(KeyEvent(now, now, a, code, 0, KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON))
            compose.waitForIdle()
        }
        // On a phone nothing is marked until a key is pressed, so the first Down marks Slate.
        if (!twoPanes) { key(KeyEvent.KEYCODE_DPAD_DOWN); waitFor("Down to mark the first game") { isSelected("card-slate") } }
        key(KeyEvent.KEYCODE_DPAD_DOWN)
        waitFor("Down to move to Parity") { isSelected("card-parity") }
        snap("16-keyboard")
        if (!twoPanes) {
            key(KeyEvent.KEYCODE_ENTER)
            waitFor("Enter to show Parity's page") { exists("detail-parity") }
        } else assertTrue("and Parity's page shows beside the list", exists("detail-parity"))
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Enter to open Parity") { exists("toast") }
        if (!twoPanes) {
            key(KeyEvent.KEYCODE_ESCAPE)
            waitFor("Escape to go back to the list") { !exists("detail-parity") && exists("card-parity") }
        }
        key(KeyEvent.KEYCODE_DPAD_UP)
        waitFor("Up to move back to Slate") { isSelected("card-slate") }

        ctrl(KeyEvent.KEYCODE_2)
        waitFor("Ctrl+2 to show History") { exists("month-title") }
        if (!twoPanes) {
            key(KeyEvent.KEYCODE_DPAD_UP); key(KeyEvent.KEYCODE_DPAD_LEFT)
            waitFor("Up and Left to reach December 8") { isSelected("day-2026-12-08") }
            key(KeyEvent.KEYCODE_ENTER)
            waitFor("Enter to open that day") { exists("day-done") }
            settle()
            key(KeyEvent.KEYCODE_ESCAPE)
            waitFor("Escape to close the sheet") { !exists("day-done") }
        } else {
            key(KeyEvent.KEYCODE_DPAD_LEFT)
            waitFor("Left to move to December 8") { isSelected("day-2026-12-08") }
        }

        ctrl(KeyEvent.KEYCODE_3)
        waitFor("Ctrl+3 to show Discover") { exists("search") }
        tap("search") { it.performClick(); it.performTextInput("nerdl") }
        key(KeyEvent.KEYCODE_E)
        waitFor("a typed letter to go in the search box") { exists("catalog-nerdle") }
        assertTrue("typing opened nothing", !exists("toast"))
        key(KeyEvent.KEYCODE_ESCAPE)
        ctrl(KeyEvent.KEYCODE_1)
        waitFor("Ctrl+1 to show Today") { exists("card-slate") }
    }

    /** Play on a game whose app isn't on the emulator opens its Play Store page. The opens are caught, not followed
     *  (stubOutgoing). */
    @Test fun playOpensTheStoreWhenTheGameIsntInstalled() {
        val pm = InstrumentationRegistry.getInstrumentation().targetContext.packageManager
        for (pkg in listOf("com.runmast.rungs", "com.runmast.slate"))
            assertTrue("$pkg is installed on the emulator: this test needs it absent", pm.getLaunchIntentForPackage(pkg) == null)
        launch(noOpen = false)
        waitFor("the shelf") { exists("play-rungs") && exists("card-slate") }
        settle(3000)
        if (exists("reminder-no")) tap("reminder-no")
        tap("play-rungs")
        intended(allOf(hasAction(Intent.ACTION_VIEW), hasData("market://details?id=com.runmast.rungs")))
        if (exists("detail-slate")) tap("card-parity")
        tap("card-slate")
        tap("detail-open")
        intended(allOf(hasAction(Intent.ACTION_VIEW), hasData("market://details?id=com.runmast.slate")))
    }

    /** The test must catch a control that does nothing: with Paste broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch("gsBreak" to "paste")
        waitFor("the shelf") { exists("card-slate") }
        settle(3000)
        try {
            tap("paste")
        } catch (e: AssertionError) {
            assertTrue(e.message!!, e.message!!.contains("Tapping paste changed nothing"))
            return
        }
        fail("The broken Paste button wasn't caught")
    }
}
