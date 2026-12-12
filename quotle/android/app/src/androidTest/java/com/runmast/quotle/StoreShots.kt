package com.runmast.quotle

import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.runmast.quotle.engine.DataFile
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Library
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The Play Store's phone screenshots, taken from the real app: a game in progress, the list of people, the results with
 * quotle.info's story, and stats. Runs only when asked (am instrument -e storeShots 1 -e class com.runmast.quotle.StoreShots),
 * so the tap test skips it. Saves PNGs to the app's external files folder, shots/, for adb pull. Silent, like the tap test.
 * Set the emulator to 1080x1920 (wm size) and dark mode first, so the shots come out 9:16 as Play asks.
 */
@RunWith(AndroidJUnit4::class)
class StoreShots {
    @get:Rule val compose = createEmptyComposeRule()

    private val args = InstrumentationRegistry.getArguments()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    /** March 1, 2026: "Hope is the thing with feathers", the quote on the feature graphic. */
    private val day = DayKey(2026, 3, 1)
    private val library = context.assets.open("quotle-data.json").use(DataFile::load).let(Library::of)
    private val quote = library.quoteFor(day)

    private fun node(tag: String): SemanticsNodeInteraction = compose.onNode(hasTestTag(tag), useUnmergedTree = true)
    private fun exists(tag: String) =
        compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()

    private fun waitFor(tag: String, ms: Long = 15000) {
        val end = System.currentTimeMillis() + ms
        while (!exists(tag)) {
            check(System.currentTimeMillis() < end) { "Timed out waiting for $tag" }
            Thread.sleep(100); compose.waitForIdle()
        }
    }

    private fun tap(tag: String) { waitFor(tag); node(tag).performClick(); compose.waitForIdle() }
    private fun pause(ms: Long) { Thread.sleep(ms); compose.waitForIdle() }

    private fun shot(name: String) {
        pause(1200)
        val dir = File(context.getExternalFilesDir(null), "shots").apply { mkdirs() }
        val bmp = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()
        File(dir, "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun guess(name: String) {
        tap("who-said-it")
        tap("search")
        node("search").performTextInput(name.split(" ").last())
        compose.waitForIdle()
        tap("person-$name")
        tap("guess-button")
        pause(1500)
    }

    @Test fun storeScreenshots() {
        assumeTrue(args.getString("storeShots") == "1")
        val i = Intent(context, MainActivity::class.java)
            .putExtra("quotleDay", day.toString()).putExtra("quotleReset", true).putExtra("quotleNoGames", true)
            .putExtra("quotleSilent", true).putExtra("quotleSkipTutorial", true)
        ActivityScenario.launch<MainActivity>(i).use {
            waitFor("who-said-it")

            // A wrong guess that shares the answer's gender but not her era, so the clues show both.
            val wrong = library.authors.first {
                it != quote.name && library.profile(it)?.gender == quote.gender && library.profile(it)?.period != quote.period
            }
            guess(wrong)
            pause(3500)  // let the "3 tries left" message fade: it sits over the title
            shot("1-quote")

            tap("who-said-it")
            shot("2-people")
            tap("picker-close")
            pause(800)

            guess(quote.name)
            waitFor("finish")
            pause(6000)  // the story from quotle.info
            shot("3-answer")

            // Down the sheet to the end of the story, today's standing and Share (a swipe on the sheet didn't scroll it).
            node("share").performScrollTo()
            shot("4-story")

            tap("close-finish")
            if (exists("ask-reminder")) tap("ask-reminder-no")
            tap("stats")
            shot("5-stats")
        }
    }
}
