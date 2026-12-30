package com.runmast.wordboxing.ui

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max

/**
 * The match screens' sizes, from the space they have: one layout that adapts by width (docs/tablet-pattern.md).
 *
 * - Under 600dp across: the phone layout, exactly as before. A tablet in split screen at half width gets this too.
 * - 600dp and up (a tablet, or a wide window): one column, at most 720 across, with the tiles and keys grown to a top size
 *   (their word's tiles 112, keys 62 x 64), so neither gets huge on a big tablet.
 * - 600dp and up and wider than tall (a tablet sideways): the words on the left, the buttons and keyboard on the right.
 *
 * The same rules are in the iPhone app's GameLayout.swift (points) and the website's CSS (px, from 768).
 */
data class GameLayout(val width: Dp, val height: Dp) {
    val wide = width >= WIDE_FROM
    val sideBySide = wide && width > height
    /** What the keyboard and the words each have across. */
    val pane: Dp = when { !wide -> width; sideBySide -> (width - SIDE * 2 - GUTTER) / 2; else -> minOf(width - SIDE * 2, COLUMN_MAX) }
    val keyGap = if (wide) 8.dp else 5.dp
    val rowGap = if (wide) 10.dp else 8.dp
    val key: Dp = if (wide) minOf(TABLET_KEY, (pane - 72.dp) / 10) else minOf(PHONE_KEY, (width - 12.dp - 45.dp - 8.dp) / 10)
    val keyHeight = when { !wide -> 48.dp; height < 640.dp -> 52.dp; else -> 64.dp }

    /** The fight: their word's tiles and yours. [fightChrome]: what the names, banner, labels and notes take of the height,
     *  and upright the knockout and the keyboard too. */
    private val fightChrome = if (sideBySide) 300.dp else (340 + 3 * 64 + 2 * 10).dp
    val theirTile: Dp = if (!wide) 58.dp else fit(pane / WORD_WIDE, (height - fightChrome) / (1.13f * (1 + MINE)))
    val myTile: Dp = if (!wide) 42.dp else theirTile * MINE
    /** Picking: the word's tiles, and the three-word plan's (a plan row is its tiles plus the R1/R2/R3 label and padding). */
    val pickTile: Dp = if (!wide) 56.dp else fit(pane / WORD_WIDE, (height - if (sideBySide) 320.dp else 560.dp) / 1.13f)
    val planTile: Dp = if (!wide) 42.dp else
        max(34.dp, minOf(72.dp, (pane - 56.dp) / WORD_WIDE, (height - if (sideBySide) 330.dp else 620.dp) / (3 * 1.13f)))
    /** The words between rounds and at the finish. */
    val roundTile: Dp = if (!wide) 42.dp else max(34.dp, minOf(68.dp, (height - 420.dp) / (2 * 1.13f)))
    val finishTile: Dp = if (wide) 42.dp else 26.dp

    /** Text grows a little on a wide screen. */
    val textScale = if (wide) 1.2f else 1f

    private fun fit(across: Dp, down: Dp) = max(MIN_TILE, minOf(TABLET_TILE, across, down))

    companion object {
        val WIDE_FROM = 600.dp
        val COLUMN_MAX = 720.dp
        /** Menus, forms and messages keep a width that's easy to read. */
        val READING_MAX = 560.dp
        val TABLET_TILE = 112.dp
        val MIN_TILE = 44.dp
        val PHONE_KEY = 38.dp
        val TABLET_KEY = 62.dp
        val GUTTER = 40.dp
        val SIDE = 24.dp
        /** Five tiles and the four gaps between them, in tiles. */
        const val WORD_WIDE = 5.52f
        /** Your tiles, in their tiles. */
        const val MINE = 0.72f
    }
}

val LocalGameLayout = staticCompositionLocalOf { GameLayout(411.dp, 860.dp) }

/** Measures the window once, at the top of the app, and tells every screen (inside the system bars). */
@Composable
fun WithGameLayout(content: @Composable () -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val bars = WindowInsets.systemBars.asPaddingValues(LocalDensity.current)
        val layout = GameLayout(maxWidth, maxHeight - bars.calculateTopPadding() - bars.calculateBottomPadding())
        CompositionLocalProvider(LocalGameLayout provides layout, content = content)
    }
}

/** Keeps menus, forms and messages to a reading width in the middle of a wide screen. Nothing changes on a phone. */
@Composable
fun Modifier.readingWidth(max: Dp = GameLayout.READING_MAX): Modifier =
    if (LocalGameLayout.current.wide) fillMaxWidth().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = max).fillMaxWidth() else this

/** What to call what the player is holding. */
@Composable
fun deviceWord() = if (LocalConfiguration.current.smallestScreenWidthDp >= 600) "tablet" else "phone"

/**
 * A match screen in three pieces: what's on top (names, the banner), the words, and the buttons with the keyboard. On a
 * phone they stack from the top with the keyboard at the bottom, as always. On a tablet upright it's the same stack in a
 * centered column; sideways the words and the keyboard sit next to each other. The pieces move rather than start again when
 * the tablet turns, and the screen that uses this keeps the typed letters itself, so a turn loses nothing.
 */
@Composable
fun MatchPanes(top: @Composable ColumnScope.() -> Unit, words: @Composable ColumnScope.() -> Unit, controls: @Composable ColumnScope.() -> Unit) {
    val layout = LocalGameLayout.current
    val movingTop = moving(top)
    val movingWords = moving(words)
    val movingControls = moving(controls)
    if (layout.sideBySide) {
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            movingTop(Modifier.widthIn(max = GameLayout.COLUMN_MAX))
            Row(Modifier.weight(1f).fillMaxWidth().padding(horizontal = GameLayout.SIDE), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(GameLayout.GUTTER)) {
                movingWords(Modifier.weight(1f))
                movingControls(Modifier.weight(1f))
            }
        }
    } else {
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            val across = if (layout.wide) Modifier.width(layout.pane) else Modifier.fillMaxWidth()
            movingTop(across)
            if (layout.wide) Spacer(Modifier.weight(1f))
            movingWords(across)
            Spacer(Modifier.weight(1f))
            movingControls(across)
            Spacer(Modifier.height(if (layout.wide) 24.dp else 10.dp))
        }
    }
}

@Composable
private fun moving(content: @Composable ColumnScope.() -> Unit): @Composable (Modifier) -> Unit {
    val latest by rememberUpdatedState(content)
    return remember { movableContentOf { m: Modifier -> Column(m, horizontalAlignment = Alignment.CenterHorizontally) { latest(this) } } }
}
