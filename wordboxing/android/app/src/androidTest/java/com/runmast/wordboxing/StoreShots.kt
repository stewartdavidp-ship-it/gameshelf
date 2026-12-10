package com.runmast.wordboxing

import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The Play store screenshots, taken by playing the app. Skipped unless the run asks for them with
 * `am instrument -e storeShots 1 -e class com.runmast.wordboxing.StoreShots`, so the tap test never runs it. The PNGs land in
 * the app's external files folder, shots/, for adb pull; the emulator's screen is set to 1080x1920 (9:16) before the run.
 */
@RunWith(AndroidJUnit4::class)
class StoreShots {
    @get:Rule val compose = createEmptyComposeRule()
    private lateinit var scenario: ActivityScenario<MainActivity>
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val dir by lazy { File(inst.targetContext.getExternalFilesDir(null), "shots").apply { mkdirs() } }

    @After fun done() { if (::scenario.isInitialized) scenario.close() }

    private fun exists(tag: String) =
        compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()

    private fun enabled(tag: String) = exists(tag) &&
        node(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Disabled) == null

    private fun node(tag: String) = compose.onNode(hasTestTag(tag), useUnmergedTree = true)

    private fun waitFor(what: String, ms: Long = 30000, ok: () -> Boolean) {
        val end = System.currentTimeMillis() + ms
        while (!ok()) {
            if (System.currentTimeMillis() > end) fail("Timed out waiting for $what")
            Thread.sleep(100); compose.waitForIdle()
        }
    }

    private fun tap(tag: String) { waitFor(tag) { exists(tag) }; node(tag).performClick(); compose.waitForIdle() }
    private fun hold(tag: String) { waitFor(tag) { exists(tag) }; node(tag).performTouchInput { longClick(durationMillis = 1200) }; compose.waitForIdle() }
    private fun type(word: String) { for (c in word) tap("key-$c") }

    private fun shot(name: String, settle: Long = 900) {
        waitFor("the message to clear", 6000) { !exists("toast") }
        Thread.sleep(settle); compose.waitForIdle()
        val bmp = inst.uiAutomation.takeScreenshot() ?: fail("No screenshot for $name").let { return }
        File(dir, "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun theirLetter(i: Int) = node("their-$i").fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)
        ?.firstOrNull()?.takeIf { it.length == 1 }

    private val order = "EASRIOTLNUDCYPMHGBKFWVZJXQ"

    @Test fun storeShots() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("storeShots") == "1")
        val i = Intent(inst.targetContext, MainActivity::class.java)
            .putExtra("wbReset", true).putExtra("wbNoGames", true).putExtra("wbSeed", "7")
        scenario = ActivityScenario.launch(i)
        compose.waitForIdle()

        // A match against the Rookie: the fight, the knockout, the finish.
        tap("home-computer"); tap("level-rookie"); tap("mode-beginner"); tap("setup-start")
        type("CRANE"); tap("pick-submit")
        var fightShot = false; var koShot = false
        var moves = 0
        while (true) {
            if (++moves > 120) fail("The match didn't finish in 120 moves")
            waitFor("my swing or the end", 60000) {
                exists("finish-title") || exists("round-title") || exists("pick-title") || enabled("knockout")
            }
            when {
                exists("finish-title") -> break
                exists("round-title") -> tap("next-round")
                exists("pick-title") -> { tap("pick-random"); tap("pick-submit") }
                else -> {
                    val shown = (0 until 5).map(::theirLetter)
                    val known = shown.count { it != null }
                    if (!fightShot && known >= 2) { shot("2-fight"); fightShot = true }
                    if (null !in shown) { hold("knockout"); tap("solve-throw") }
                    else if (!koShot && known >= 3) {
                        hold("knockout")
                        shot("3-knockout")
                        koShot = true
                        tap("solve-cancel")
                    } else tap("key-${order.first { enabled("key-$it") }}")
                }
            }
        }
        shot("4-finish", 1500)
        tap("finish-home")
        shot("1-home")

        // How to play, from the menu.
        tap("menu"); tap("menu-howto")
        shot("6-howto")
        tap("back"); tap("back")

        // Pass & Play, Advanced: the three-word plan, checked.
        tap("home-passplay")
        node("name-red").performClick(); node("name-red").performTextReplacement("Ann")
        node("name-blue").performClick(); node("name-blue").performTextReplacement("Bo")
        Espresso.closeSoftKeyboard()
        tap("mode-advanced"); tap("setup-start")
        for (w in listOf("CRANE", "SPLIT", "DOUGH")) type(w)
        shot("5-plan")
    }
}
