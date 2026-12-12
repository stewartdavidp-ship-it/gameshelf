package com.runmast.wordboxing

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
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.printToString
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
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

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
