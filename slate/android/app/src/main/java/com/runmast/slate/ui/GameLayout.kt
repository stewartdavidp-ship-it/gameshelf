package com.runmast.slate.ui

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
 * - 600dp and up (a tablet, or a wide window): one column, at most 720dp across, with the board and the keyboard grown
 *   to a top size (tiles 84dp, keys 72dp), so neither gets huge on a big tablet.
 * - 600dp and up and wider than tall (a tablet sideways): the board on the left, the scores and keyboard on the right.
 */
class GameLayout(width: Dp, height: Dp) {
    val wide = width >= WIDE_FROM
    val sideBySide = wide && width > height
    val tile: Dp
    val key: Dp
    /** The column's width when wide and upright; the whole width otherwise. */
    val columnWidth: Dp

    init {
        val w = width.value; val h = height.value
        when {
            !wide -> {
                // The phone layout, unchanged: tiles as big as fit, 5 tiles + the score column across, and the board's share of the height.
                tile = max(MIN_TILE, min(PHONE_TILE, min((w - 48) / 5.9f - 6, (h - 360) / 8.9f))).dp
                key = min(PHONE_KEY, (w - 32 - 6 * 6) / 7).dp
                columnWidth = width
            }
            sideBySide -> {
                val pane = (w - 48 - 40) / 2   // padding at the sides, and a gutter between the halves
                tile = max(MIN_TILE, min(TABLET_TILE, min(pane / BOARD_WIDE, (h - 96) / BOARD_TALL))).dp
                key = max(30f, min(TABLET_KEY, (min(pane, 560f) - 6 * 8) / 7)).dp
                columnWidth = width
            }
            else -> {
                val column = min(w - 64, COLUMN_MAX)
                // Header, scores, the hint and a keyboard of 72dp keys take about 470dp of the height.
                tile = max(MIN_TILE, min(TABLET_TILE, min(column / BOARD_WIDE, (h - 470) / BOARD_TALL))).dp
                key = min(TABLET_KEY, (min(column, 560f) - 6 * 8) / 7).dp
                columnWidth = column.dp
            }
        }
    }

    /** Text grows a little on a wide screen. */
    val textScale get() = if (wide) 1.15f else 1f
    val keyGap get() = if (wide) 8.dp else 6.dp

    companion object {
        val WIDE_FROM = 600.dp
        const val PHONE_TILE = 58f; const val TABLET_TILE = 84f
        const val PHONE_KEY = 52f; const val TABLET_KEY = 72f
        const val COLUMN_MAX = 720f
        const val MIN_TILE = 34f
        /** The board is about 7.6 tiles wide (5 squares, their gaps, the score column and the matching space on the
         *  left) and 8.91 tiles tall (8 rows and their gaps). */
        const val BOARD_WIDE = 7.6f; const val BOARD_TALL = 8.91f
    }
}

/** True when the app's window is 600dp or more across: sheets show as a card in the middle, pages keep a reading width. */
val LocalWide = compositionLocalOf { false }
