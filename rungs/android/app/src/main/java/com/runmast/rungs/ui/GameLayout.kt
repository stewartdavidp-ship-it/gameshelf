package com.runmast.rungs.ui

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min

/**
 * The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md), the same
 * numbers as the iPhone app's GameLayout.swift.
 *
 * - Under 600dp across: the phone layout, exactly as before. A tablet in split screen at half width gets this too.
 * - 600dp and up (a tablet, or a wide window): one column, at most 680dp across, with the rungs and the word tiles grown
 *   to a top size (rungs 124dp, tiles 92dp), so neither gets huge on a big tablet.
 * - 600dp and up and wider than tall (a tablet sideways): the ladder on the left, the words and buttons on the right.
 *
 * The ladder is the piece that gives: it fits its four rungs into whatever height is left, between 46dp and [rungMax], so
 * only the tiles need a height of their own here.
 */
class GameLayout(width: Dp, height: Dp) {
    val wide = width >= WIDE_FROM
    val sideBySide = wide && width > height
    /** A word tile's height. Its width is a quarter of the words' width. */
    val tile: Dp
    /** The width of the four columns of words. */
    val wordsWidth: Dp
    /** The column's width when wide and upright; the whole width otherwise. */
    val columnWidth: Dp

    init {
        val w = width.value; val h = height.value
        when {
            !wide -> { tile = PHONE_TILE.dp; columnWidth = width; wordsWidth = width - 32.dp }
            sideBySide -> {
                val pane = (w - 48 - GUTTER) / 2   // padding at the sides, and a gutter between the halves
                tile = max(PHONE_TILE, min(TABLET_TILE, h * 0.13f)).dp
                columnWidth = width
                wordsWidth = min(pane, PANE_MAX).dp
            }
            else -> {
                columnWidth = min(w - 64, COLUMN_MAX).dp
                // The header, tries, note and buttons take about 260dp and a comfortable ladder 330 more.
                tile = max(PHONE_TILE, min(TABLET_TILE, (h - 590) / 5)).dp
                wordsWidth = columnWidth
            }
        }
    }

    // What the ladder grows to when there's height for it.
    val rungMax get() = if (wide) TABLET_RUNG else PHONE_RUNG
    val rungGapMax get() = if (wide) 34f else 22f
    val rungFontMax get() = if (wide) 30f else 20f

    val wordFont get() = if (wide) max(17f, tile.value * 0.24f) else 15f
    val pictureFont get() = if (wide) tile.value * 0.56f else 30f
    val tileGap get() = if (wide) 12.dp else 8.dp
    val button get() = if (wide) 60.dp else 52.dp
    /** Text grows a little on a wide screen. */
    val textScale get() = if (wide) 1.15f else 1f
    /** Where the ladder's middle is across the screen: the win's sparks rise from it. */
    val ladderX get() = if (sideBySide) 0.25f else 0.5f

    /** A rung's height, and the gap between rungs, when the ladder has this much height to itself. */
    fun rungs(height: Dp): Pair<Dp, Dp> {
        val gap = max(10f, min(rungGapMax, height.value * 0.05f))
        return max(46f, min(rungMax, (height.value - gap * 3 - 24) / 4)).dp to gap.dp
    }

    companion object {
        val WIDE_FROM = 600.dp
        const val COLUMN_MAX = 680f; const val PANE_MAX = 560f
        const val PHONE_TILE = 52f; const val TABLET_TILE = 92f
        const val PHONE_RUNG = 74f; const val TABLET_RUNG = 124f
        const val GUTTER = 40f
    }
}

/** True when the app's window is 600dp or more across: sheets show as a card in the middle, pages keep a reading width. */
val LocalWide = compositionLocalOf { false }
