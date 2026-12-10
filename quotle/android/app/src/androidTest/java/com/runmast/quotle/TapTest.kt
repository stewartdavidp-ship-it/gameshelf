package com.runmast.quotle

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
import androidx.compose.ui.test.performTextInput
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
import com.runmast.quotle.engine.DataFile
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Library
import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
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
 * The tap test: taps every control in Quotle and fails on any tap that changes nothing, the way Slate's does. A tap
 * "changes something" when the screen's semantics tree changes (ignoring the once-a-second countdown) or the app sends
 * something out (share, links), which the test catches instead of opening. At the end, every tappable control the test
 * ever saw must have been tapped. Always silent (quotleSilent): the build Macs stay quiet.
 *
 * Runs on the quotle-test emulator, one test at a time, through ServiceHouse's `android.py tap-test quotle`.
 */
@RunWith(AndroidJUnit4::class)
class TapTest {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    /** March 1, 2026: Emily Dickinson, on the website and in the app. */
    private val day = DayKey(2026, 3, 1)
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val library = context.assets.open("quotle-data.json").use(DataFile::load).let(Library::of)
    private val quote = library.quoteFor(day)
    private val answer = quote.name
    /** Someone quotle.info's (made-up, for the test) fact-check says this line gets pinned on. */
    private val mixup = library.authors.first { it != answer && library.profile(it)?.period != quote.period }

    private val seen = mutableSetOf<String>()
    private val tapped = mutableSetOf<String>()
    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Buttons that are alternatives to each other: one run can only take one path through the dialog. */
    private val alternatives = setOf("ask-reminder-yes", "confirm-give-up", "name-keep", "name-change")

    private fun story() = buildJsonObject {
        put("dayNumber", quote.number)
        put("confidence", "verified")
        putJsonObject("answer") { put("sourceLine", "From a poem, about 1861.") }
        putJsonObject("misattribution") {
            put("heading", "Who else gets credit")
            putJsonArray("items") { addJsonObject { put("who", mixup); put("tag", "misattribution"); put("why", "A <em>test</em> mix-up.") } }
        }
        putJsonObject("context") { putJsonArray("lead") { add(kotlinx.serialization.json.JsonPrimitive("A line for the tap test.")) } }
    }.toString()

    private fun launch(skipTutorial: Boolean = true, vararg extra: Pair<String, String>) {
        val i = Intent(context, MainActivity::class.java)
            .putExtra("quotleDay", day.toString()).putExtra("quotleReset", true).putExtra("quotleNoGames", true)
            .putExtra("quotleOffline", true).putExtra("quotleSilent", true).putExtra("quotleStoryFixture", story())
        if (skipTutorial) i.putExtra("quotleSkipTutorial", true)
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

    /** Groups like person-Mark Twain and rail-Renaissance count as one control each for coverage. */
    private fun group(tag: String) = when {
        tag.startsWith("person-") -> "person"
        tag.startsWith("rail-") -> "rail"
        else -> tag
    }

    private fun snapshot(): String {
        compose.onAllNodes(tagged.and(tappable), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)
            .forEach { seen += group(it.config[SemanticsProperties.TestTag]) }
        return compose.onAllNodes(isRoot(), useUnmergedTree = true).printToString(Int.MAX_VALUE)
            .replace(Regex("""Next quote in \d+h \d+m \d+s"""), "Next quote in …")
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

    /** Waits until nothing on screen has changed for a while: the ink, a guess's tiles turning over. */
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
        // A control below the fold (Share, under a long story) is brought into view first, as a person would scroll to it.
        // The scroll happens before the "before" snapshot, so moving the page never counts as the tap doing something.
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

    private fun hold(tag: String) = tap(tag) { it.performTouchInput { longClick(durationMillis = 1200) } }
    private fun back() { Espresso.pressBack(); compose.waitForIdle() }

    /** Opens the list, finds someone by typing, and guesses them. */
    private fun guess(name: String) {
        tap("who-said-it")
        tap("search")
        node("search").performTextInput(name.split(" ").last())
        compose.waitForIdle()
        tap("person-$name")
        tap("guess-button")
        settle()
    }

    // The tests

    @Test fun everyControlDoesSomething() {
        launch()
        settle()
        assertEquals("Emily Dickinson", answer)

        // Hold the quote to hear it (silent here), and again to stop.
        hold("quote-card"); hold("quote-card")

        // A quick tap on a quill button only explains; holding it spends.
        tap("quill-letter")
        hold("quill-letter")
        settle()

        // The list: jump to the last era, clear a search, close.
        tap("who-said-it")
        tap("rail-${Eras.all.last { e -> library.authors.any { library.profile(it)?.period == e } }}")
        tap("search")
        node("search").performTextInput("zz")
        compose.waitForIdle()
        tap("clear-search")
        tap("picker-close")

        // A famous mix-up costs nothing.
        guess(mixup)
        waitFor("the mix-up card") { exists("mixup") }
        tap("mixup-close")

        // A plain miss, then the give-up question (not taken).
        guess(library.authors.first { it != answer && it != mixup && library.profile(it)?.gender != quote.gender })
        tap("give-up")
        tap("keep-guessing")

        // Down to five, then the right answer.
        hold("quill-five")
        settle()
        guess(answer)
        waitFor("the results sheet", 15000) { exists("finish") }
        settle()

        // The results sheet.
        tap("standing")
        if (exists("quotle-info-link")) tap("quotle-info-link")
        tap("share")
        tap("reminder-switch"); tap("reminder-switch")
        tap("finish-x")
        if (exists("ask-reminder")) tap("ask-reminder-no")
        tap("see-story")
        tap("close-finish")
        if (exists("ask-reminder")) tap("ask-reminder-no")

        // The top bar.
        tap("stats"); tap("back")
        tap("leaderboards")

        // The menu.
        tap("menu"); tap("menu-how"); tap("back")
        tap("menu"); tap("menu-mode"); tap("mode-hard"); tap("mode-easy"); tap("mode-done")
        tap("menu"); tap("menu-reminder"); tap("reminder-toggle")
        tap("reminder-time"); tap("time-ok"); tap("reminder-toggle"); tap("reminder-done")
        tap("menu"); tap("menu-haptics"); tap("menu-haptics"); back()
        tap("menu"); tap("menu-achievements")
        tap("menu"); tap("menu-about"); tap("link-web"); tap("link-quotle-info"); tap("link-shelf"); tap("link-privacy"); tap("back")
        tap("menu"); tap("menu-practice"); tap("start-practice")
        waitFor("practice") { exists("back-to-today") }
        tap("back-to-today")

        val missed = seen - tapped - alternatives
        assertTrue("Never tapped: $missed", missed.isEmpty())
    }

    /** Giving up ends the day and shows who said it. */
    @Test fun givingUp() {
        launch()
        settle()
        guess(mixup)
        tap("mixup-close")
        guess(library.authors.first { it != answer && it != mixup })
        tap("give-up")
        tap("confirm-give-up")
        waitFor("the results sheet", 15000) { exists("finish") }
        waitFor("the answer") { exists("answer") }
    }

    /** The test must catch a control that does nothing: with the menu button broken on purpose, tapping it must fail. */
    @Test fun catchesABrokenControl() {
        launch(true, "quotleBreak" to "menu")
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
        launch(skipTutorial = false)
        tap("tutorial-next")
        tap("tutorial-skip")
        waitFor("the quote") { exists("quote-card") }
    }
}
