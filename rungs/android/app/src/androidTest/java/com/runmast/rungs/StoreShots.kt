package com.runmast.rungs

import android.Manifest
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import com.runmast.rungs.engine.DayKey
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Puzzle
import org.junit.After
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The Play store's phone screenshots, taken from the real app (rungs/android/store/). Skipped in the tap test: it runs only
 * with `am instrument -e storeShots 1 -e class com.runmast.rungs.StoreShots`, on rungs-test at 1080x1920 in dark mode. The
 * pictures land in the app's external files folder (shots/), for adb pull.
 */
@RunWith(AndroidJUnit4::class)
class StoreShots {
    @get:Rule val compose = createEmptyComposeRule()
    @get:Rule val notifications: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)

    private val day = DayKey(2026, 3, 1)
    private var scenario: ActivityScenario<MainActivity>? = null
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @After fun done() { scenario?.close() }

    private fun launch(skipTutorial: Boolean) {
        val i = Intent(instrumentation.targetContext, MainActivity::class.java)
            .putExtra("rungsDay", day.toString()).putExtra("rungsReset", true).putExtra("rungsNoGames", true)
        if (skipTutorial) i.putExtra("rungsSkipTutorial", true)
        scenario = ActivityScenario.launch(i)
        compose.waitForIdle()
    }

    private fun exists(tag: String) =
        compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()

    private fun waitFor(what: String, ms: Long = 10000, ok: () -> Boolean) {
        val end = System.currentTimeMillis() + ms
        while (!ok()) {
            if (System.currentTimeMillis() > end) fail("Timed out waiting for $what")
            Thread.sleep(100); compose.waitForIdle()
        }
    }

    private fun tap(tag: String) {
        waitFor("$tag to appear") { exists(tag) }
        runCatching { compose.onNode(hasTestTag(tag), useUnmergedTree = true).performScrollTo() }
        compose.onNode(hasTestTag(tag), useUnmergedTree = true).performClick()
        compose.waitForIdle()
    }

    private fun word(p: Puzzle, id: Int) = "word-${p.word(id)}"

    private fun pair(p: Puzzle, pi: Int) { val (a, b) = p.pairs[pi]; tap(word(p, a)); tap(word(p, b)) }

    /** Waits for animations and messages to finish, then saves the screen as NAME.png. */
    private fun shot(name: String, waitMs: Long = 1800) {
        Thread.sleep(waitMs); compose.waitForIdle()
        val bitmap = instrumentation.uiAutomation.takeScreenshot() ?: fail("No screenshot for $name")
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "shots").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { (bitmap as Bitmap).compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test fun storeShots() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("storeShots") == "1")

        // 1. Today's board, two pairs on the ladder.
        launch(skipTutorial = true)
        val p = Game.daily(day).puzzle
        pair(p, p.order[0]); pair(p, p.order[1])
        shot("01-board")

        // 2. Every pair holds but two rungs are swapped: the climb asks to name the hidden ladder.
        pair(p, p.order[3])
        waitFor("the last pair to stack itself") { exists("rung-3") }
        Thread.sleep(800)
        tap("climb")
        waitFor("the ladder question", 20000) { exists("ladder-question") }
        shot("02-ladder-question")
        Espresso.pressBack(); compose.waitForIdle()
        waitFor("the question to close") { !exists("ladder-question") }

        // 3. Solved: the results sheet.
        tap("reset"); Thread.sleep(600)
        for (pi in p.order.dropLast(1)) pair(p, pi)
        waitFor("the last pair to stack itself") { exists("rung-3") }
        Thread.sleep(800)
        tap("climb")
        waitFor("the results sheet", 20000) { exists("finish") }
        shot("03-solved", 2500)

        // 4. Stats.
        tap("close-finish")
        if (exists("ask-reminder-no")) tap("ask-reminder-no")
        tap("menu"); tap("menu-stats")
        shot("04-stats")

        // 5. Past climbs.
        Espresso.pressBack(); compose.waitForIdle()
        tap("menu"); tap("menu-past")
        shot("05-past")
        scenario?.close()

        // 6. First launch: how to play.
        launch(skipTutorial = false)
        waitFor("the intro") { exists("tutorial") }
        shot("06-intro")
    }
}
