package com.runmast.gameshelf

import androidx.compose.ui.graphics.Color
import com.runmast.gameshelf.data.GameApps
import com.runmast.gameshelf.data.GameApps.Target.App
import com.runmast.gameshelf.data.GameApps.Target.Link
import com.runmast.gameshelf.data.Original
import org.junit.Assert.assertEquals
import org.junit.Test

/** Play opens one of our games in its own app when it's installed, else its Play Store page; other games open their link.
 *  The same cases as the iPhone app's PlayTargetsTests (ResultsReaderTests.swift). */
class PlayTargetsTest {
    @Test fun ourGamesTryTheirAppThenThePlayStore() {
        for (o in Original.all.filter { it.onPlay }) {
            assertEquals(o.name, listOf(App("com.runmast.${o.id}"),
                                        Link("market://details?id=com.runmast.${o.id}"),
                                        Link("https://play.google.com/store/apps/details?id=com.runmast.${o.id}")),
                         GameApps.playTargets(o.id, null))
        }
    }

    /** The games with a public Play Store page (play.google.com, 2026-12-13). Slate's isn't public yet. */
    @Test fun whichGamesAreOnPlay() {
        assertEquals(listOf("parity", "rungs", "quotle", "wordboxing"), Original.all.filter { it.onPlay }.map { it.id })
    }

    @Test fun aGameWithNoListingFallsBackToItsWebsite() {
        assertEquals(listOf(App("com.runmast.slate"), Link("https://gameshelf.co/slate/")), GameApps.playTargets("slate", null))
        val o = Original("newgame", "New", "", Color.Gray, "https://gameshelf.co/newgame/", onPlay = false)
        assertEquals(listOf(App("com.runmast.newgame"), Link("https://gameshelf.co/newgame/")),
                     GameApps.playTargets("newgame", null, listOf(o)))
    }

    @Test fun ourGamesIgnoreTheCatalogLink() {
        assertEquals(App("com.runmast.rungs"), GameApps.playTargets("rungs", "https://gameshelf.co/rungs/").first())
        assertEquals(3, GameApps.playTargets("rungs", "https://gameshelf.co/rungs/").size)
    }

    @Test fun otherGamesOpenTheirLink() {
        val wordle = "https://www.nytimes.com/games/wordle"
        assertEquals(listOf(Link(wordle)), GameApps.playTargets("wordle", wordle))
        assertEquals(emptyList<GameApps.Target>(), GameApps.playTargets("nolink", null))
    }
}
