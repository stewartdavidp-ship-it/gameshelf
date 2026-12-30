package com.runmast.gameshelf

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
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
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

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
        for (p in listOf("spine-", "card-", "play-", "day-2", "history-", "catalog-", "toggle-", "chip-", "up-", "down-", "remove-", "shelf-add-", "tab-"))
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

        // Today. The reminder is asked once, after results arrive from a game.
        tap("reminder-no")
        tap("spine-slate"); tap("back")
        tap("card-slate")
        tap("detail-shelf"); tap("detail-shelf"); tap("detail-open")
        tap("result-$day-easy"); tap("result-share")
        tap("back")
        tap("play-rungs")
        tap("paste")
        settle()
        tap("share-day")
        tap("card-wordle"); tap("result-$day-"); tap("result-delete"); tap("back")

        // History.
        tap("tab-history")
        tap("month-prev"); tap("month-next")
        tap("day-2026-12-08"); settle(); tap("day-share"); tap("day-done"); settle()
        tap("history-parity"); tap("back")

        // Discover.
        tap("tab-discover")
        tap("search") { it.performClick(); it.performTextInput("wordle") }
        tap("search-clear")
        tap("chip-NYT Games"); tap("chip-All")
        tap("toggle-wordle"); tap("toggle-wordle")
        tap("catalog-wordle"); settle()
        tap("catalog-play"); tap("catalog-shelf"); tap("catalog-shelf"); tap("catalog-done"); settle()

        // More.
        tap("tab-more")
        tap("goal-minus"); tap("goal-plus")
        tap("reminder-toggle"); tap("reminder-time"); tap("time-ok"); tap("reminder-toggle")
        tap("haptics-toggle"); tap("haptics-toggle")
        tap("more-leaderboards"); tap("more-feedback"); tap("more-privacy")
        tap("more-about"); tap("link-web"); tap("link-privacy"); tap("back")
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

    /** Play on a game whose app isn't on the emulator opens its Play Store page, or its website when it has no listing
     *  (Slate). The opens are caught, not followed (stubOutgoing). */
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
        tap("card-slate")
        tap("detail-open")
        intended(allOf(hasAction(Intent.ACTION_VIEW), hasData("https://gameshelf.co/slate/")))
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
