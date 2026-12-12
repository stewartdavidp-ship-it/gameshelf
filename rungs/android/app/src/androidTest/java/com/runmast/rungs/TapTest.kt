package com.runmast.rungs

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
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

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

    // The tests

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
