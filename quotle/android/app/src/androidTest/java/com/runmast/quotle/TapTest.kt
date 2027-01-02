package com.runmast.quotle

import android.Manifest
import android.app.Activity
import android.app.Instrumentation
import android.app.UiAutomation
import android.content.Intent
import android.graphics.Bitmap
import android.os.SystemClock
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
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.printToString
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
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
import org.junit.Assert.assertFalse
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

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

    /** quotle.info's own record for the test day's quote (shortened), so the tablet screenshots read like the real app. */
    private val realStory = """
    {
     "dayNumber": 53,
     "confidence": "verified",
     "answer": {
      "authorName": "Emily Dickinson",
      "sourceLine": "This is the genuine opening of Dickinson&rsquo;s poem &mdash; catalogued J254 (Johnson) / Fr314 (Franklin) &mdash; copied into her hand-sewn Fascicle&nbsp;13 around 1861 and first printed in <a href=\"https://en.wikipedia.org/wiki/%22Hope%22_is_the_thing_with_feathers\" target=\"_blank\" rel=\"noopener\">Poems by Emily Dickinson, Second Series</a> in 1891. Her own text reads &ldquo;Hope&rdquo; in quotation marks and joins the two lines with a dash, not a hyphen."
     },
     "misattribution": {
      "heading": "It&rsquo;s really hers &mdash; but the wording gets tidied up",
      "intro": "Unusually for a famous quotation, the attribution here is correct: these are Dickinson&rsquo;s own words. What travels online is a lightly altered rendering."
     },
     "context": {
      "heading": "Why it endures",
      "lead": [
       "Written around 1861, the poem casts hope as a small bird that &ldquo;perches in the soul&rdquo; and sings on regardless of the storm, never asking anything in return. Its plain ballad meter and gentle metaphor have made it one of the most quoted consolations in English."
      ]
     },
     "author": {
      "name": "Emily Dickinson",
      "bio": "<strong>Emily Dickinson</strong> (1830&ndash;1886) was an American poet who lived much of her life in near-seclusion in Amherst, Massachusetts, and published almost nothing while alive. After her death her sister found some 1,800 poems, many stitched into hand-sewn booklets called fascicles. Her compressed lines, slant rhyme and idiosyncratic dashes &mdash; on display in this poem &mdash; made her, posthumously, one of the central figures of American poetry."
     }
    }
    """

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
        if (isTablet) inst.uiAutomation.setRotation(UiAutomation.ROTATION_UNFREEZE)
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

    /** True on a tablet held sideways: the list is always open beside the quote, so there's nothing to open or close. */
    private val beside get() = !exists("who-said-it") && exists("search")

    private fun isFocused(tag: String) = node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Focused) == true
    private fun typed() = node("search").fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text

    /** Types in the search box. On a tablet with a keyboard it's ready without a tap, and then a tap there changes nothing. */
    private fun search(text: String) {
        waitFor("the search box") { exists("search") }
        if (isFocused("search")) tapped += "search" else tap("search")
        node("search").performTextInput(text)
        compose.waitForIdle()
    }

    /** Opens the list, finds someone by typing, and guesses them. */
    private fun guess(name: String) {
        if (!beside) tap("who-said-it")
        search(name.split(" ").last())
        tap("person-$name")
        tap("guess-button")
        settle()
    }

    // Tablets: `android.py tap-test quotle --tablet` passes tablet=1

    private val inst get() = InstrumentationRegistry.getInstrumentation()
    private val isTablet get() = InstrumentationRegistry.getArguments().getString("tablet") == "1"

    /**
     * Saves a screenshot to the app's files/snaps folder; ServiceHouse's tap test brings them back with the log. On a
     * tablet the names start with "tablet-".
     */
    private fun snap(name: String, finished: Boolean = true) {
        compose.waitForIdle()
        if (finished) {
            // The rule runs animations on its own clock: let the quote, the seal and the tiles finish, and a toast go.
            compose.mainClock.advanceTimeBy(4000)
            for (i in 0 until 40) if (exists("toast")) Thread.sleep(100) else break
            compose.waitForIdle()
        }
        val bmp = inst.uiAutomation.takeScreenshot() ?: return
        val dir = context.getExternalFilesDir("snaps") ?: return
        dir.mkdirs()
        File(dir, (if (isTablet) "tablet-" else "") + "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** Turns the device until the screen is upright (portrait) or sideways, whichever way round it was made. */
    private fun turn(portrait: Boolean) {
        for (r in listOf(Surface.ROTATION_0, Surface.ROTATION_90, Surface.ROTATION_270)) {
            inst.uiAutomation.setRotation(r)
            Thread.sleep(1500)
            if (::scenario.isInitialized) compose.waitForIdle()
            val m = inst.uiAutomation.takeScreenshot() ?: continue
            if ((m.height > m.width) == portrait) return
        }
        fail("Couldn't turn the tablet ${if (portrait) "upright" else "sideways"}")
    }

    private fun key(code: Int) { inst.sendKeyDownUpSync(code); compose.waitForIdle() }

    /** The guess button names the person it guesses. */
    private fun picked(name: String) = exists("guess-button") && node("person-$name").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true

    /**
     * A tablet turns mid-game: half a guess survives a turn both ways, a guess is made sideways, and the game ends and
     * stays ended through a turn. Skipped on phones, which stay upright.
     */
    @Test fun tabletTurnsMidGame() {
        assumeTrue("tablet only: phones stay upright", isTablet)
        launch(true, "quotleStoryFixture" to realStory)
        turn(portrait = true)
        settle()
        snap("1-upright")
        tap("who-said-it")
        search("Wild")
        assertTrue("typing keeps the upright layout: the keyboard doesn't make it look sideways", exists("picker-close"))
        tap("person-Oscar Wilde")
        snap("2-upright-list")

        turn(portrait = false)
        waitFor("the list beside the quote") { exists("search") && !exists("picker-close") }
        snap("3-sideways-midguess", finished = false)   // straight after the turn: a quote being written in again would be blank here
        assertFalse("sideways there's no button to open the list", exists("who-said-it"))
        assertEquals("what was typed is kept through the turn", "Wild", typed())
        assertTrue("the pick is kept through the turn", picked("Oscar Wilde"))

        turn(portrait = true)
        waitFor("the list to open upright, with the guess still in it") { exists("picker-close") }
        assertEquals("Wild", typed())
        assertTrue("the pick is kept through the turn back", picked("Oscar Wilde"))

        turn(portrait = false)
        waitFor("the list beside the quote again") { !exists("picker-close") }
        tap("guess-button")
        settle()
        assertTrue("What You Know shows beside the list", exists("know-card"))
        assertEquals("the search box is empty again after a guess", "", typed())
        snap("4-sideways-guessed")

        search("Whit")
        Thread.sleep(1500)
        snap("5-sideways-typing")
        node("search").performTextClearance()
        hold("quill-letter")
        settle()
        tap("menu"); snap("6-sideways-menu"); back()
        tap("give-up"); snap("7-sideways-give-up"); tap("keep-guessing")

        guess(answer)
        waitFor("the results, sideways", 15000) { exists("finish") }
        settle()
        snap("8-sideways-results")
        tap("finish-x")
        if (exists("ask-reminder")) tap("ask-reminder-no")
        waitFor("the story beside the quote") { exists("story") }
        settle()
        snap("9-sideways-finished")
        tap("menu"); tap("menu-how"); snap("10-sideways-how"); tap("back")
        turn(portrait = true)
        waitFor("the finished game, upright") { exists("see-story") && !exists("story") }
        settle()
        snap("11-upright-finished")
        tap("see-story")
        Thread.sleep(800)
        snap("12-upright-results")
    }

    /** Split screen at half a tablet's width (507dp, from the debug switch quotleNarrow) gets the phone layout, and plays. */
    @Test fun tabletNarrowWindow() {
        assumeTrue("tablet only", isTablet)
        launch(true, "quotleNarrow" to "507", "quotleStoryFixture" to realStory)
        turn(portrait = false)
        settle()
        snap("13-half-width")
        assertFalse("the list isn't open beside the quote", exists("search"))
        tap("who-said-it")
        waitFor("the list, as a sheet") { exists("search") }
        tap("picker-close")
    }

    /**
     * A hardware keyboard (a tablet's, mostly, but any phone can have one): typing finds a name, Delete takes a letter back,
     * the arrows move the pick, Return picks and then guesses, and Escape puts the results away.
     */
    @Test fun hardwareKeyboardTypes() {
        launch(true, "quotleStoryFixture" to realStory)
        if (isTablet) {
            turn(portrait = true)
            settle()
            key(KeyEvent.KEYCODE_ENTER)
            waitFor("Return to open the list, upright") { exists("picker-close") }
            key(KeyEvent.KEYCODE_ESCAPE)
            waitFor("Escape to put the list away") { !exists("picker-close") }
            turn(portrait = false)
        }
        settle()
        if (!beside) { key(KeyEvent.KEYCODE_ENTER); waitFor("Return to open the list") { exists("search") } }
        if (!isFocused("search")) node("search").performClick()
        waitFor("the search box to be ready") { isFocused("search") }
        for (k in listOf(KeyEvent.KEYCODE_T, KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_X)) key(k)
        waitFor("the letters in the search box") { typed()?.lowercase() == "twax" }
        key(KeyEvent.KEYCODE_DEL)
        waitFor("Delete to take the last letter back") { typed()?.lowercase() == "twa" }
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Return to pick the first match") { picked("Mark Twain") }
        snap("14-keyboard")
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Return again to guess") { exists("know-card") }
        settle()
        snap("15-keyboard-guessed")

        if (!beside) { key(KeyEvent.KEYCODE_ENTER); waitFor("Return to open the list again") { exists("search") } }
        if (!isFocused("search")) node("search").performClick()
        key(KeyEvent.KEYCODE_DPAD_DOWN)
        waitFor("the down arrow to pick the first person") { exists("guess-button") }
        node("search").performTextClearance()
        for (k in listOf(KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_I, KeyEvent.KEYCODE_C, KeyEvent.KEYCODE_K, KeyEvent.KEYCODE_I)) key(k)
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("Return to pick the answer, not the arrow's pick") { picked(answer) }
        key(KeyEvent.KEYCODE_ENTER)
        waitFor("the results", 15000) { exists("finish") }
        settle()
        // A phone's results are Android's own bottom sheet, which closes on Back and takes no notice of Escape.
        if (isTablet) key(KeyEvent.KEYCODE_ESCAPE) else back()
        waitFor("the results to be put away from the keyboard") { !exists("finish") }
    }

    private fun bounds(tag: String) = node(tag).fetchSemanticsNode().let { it.boundsInWindow.translate(it.positionOnScreen - it.positionInWindow) }

    /** A touch the way the screen sends it, through Android itself: Compose's own test clicks skip Android's "touch mode". */
    private fun touch(tag: String) {
        val b = bounds(tag)
        val down = SystemClock.uptimeMillis()
        for ((what, at) in listOf(MotionEvent.ACTION_DOWN to down, MotionEvent.ACTION_UP to down + 60)) {
            val e = MotionEvent.obtain(down, at, what, b.center.x, b.center.y, 0)
            inst.sendPointerSync(e); e.recycle()
        }
        compose.waitForIdle()
    }

    /** Return counts the first time after a touch, whether or not Tab had moved the focus to a button before it. */
    @Test fun returnWorksRightAfterATouch() {
        launch()
        if (isTablet) turn(portrait = true)
        settle()
        for (tabFirst in listOf(false, true)) {
            if (tabFirst) { touch("quote-card"); key(KeyEvent.KEYCODE_TAB) }
            touch("quote-card")
            Thread.sleep(500)
            key(KeyEvent.KEYCODE_ENTER)
            waitFor("the first Return after a touch to open the list (Tab first: $tabFirst)", 4000) { exists("picker-close") }
            tap("picker-close")
            waitFor("the list to go") { !exists("picker-close") }
        }
    }

    /** A tablet held sideways: touching the quote while you type leaves the search box ready for the next letter. */
    @Test fun tabletTouchKeepsTheSearchBox() {
        assumeTrue("tablet only", isTablet)
        launch()
        turn(portrait = false)
        settle()
        touch("search")
        waitFor("the search box to be ready") { isFocused("search") }
        key(KeyEvent.KEYCODE_T)
        touch("quote-card")
        assertTrue("the search box keeps its place", isFocused("search"))
        key(KeyEvent.KEYCODE_W)
        waitFor("both letters in the search box") { typed()?.lowercase() == "tw" }
    }

    /** The results' ✕ is below the clock and battery, even when the story is long enough to fill the screen. */
    @Test fun resultsStayBelowTheStatusBar() {
        launch(true, "quotleStoryFixture" to realStory)
        if (isTablet) turn(portrait = true)
        settle()
        guess(answer)
        waitFor("the results", 15000) { exists("finish") }
        settle()
        snap("16-results-long-story")
        var bar = 0
        scenario.onActivity { bar = ViewCompat.getRootWindowInsets(it.window.decorView)!!.getInsets(WindowInsetsCompat.Type.statusBars()).top }
        assertTrue("there is a status bar to stay clear of", bar > 0)
        val top = bounds("finish-x").top
        assertTrue("the ✕ starts at $top, under the status bar, which ends at $bar", top >= bar)
    }

    // The tests

    @Test fun everyControlDoesSomething() {
        launch()
        if (isTablet) turn(portrait = true)
        settle()
        snap("start")
        assertEquals("Emily Dickinson", answer)

        // Hold the quote to hear it (silent here), and again to stop.
        hold("quote-card"); hold("quote-card")

        // A quick tap on a quill button only explains; holding it spends.
        tap("quill-letter")
        hold("quill-letter")
        settle()

        // The list: jump to the last era, clear a search, close.
        if (!beside) tap("who-said-it")
        tap("rail-${Eras.all.last { e -> library.authors.any { library.profile(it)?.period == e } }}")
        search("zz")
        tap("clear-search")
        if (!beside) { snap("list"); tap("picker-close") }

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
        snap("results")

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
        if (isTablet) turn(portrait = true)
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
