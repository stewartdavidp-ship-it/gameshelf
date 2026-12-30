package com.runmast.parity.ui

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min

/**
 * The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md), the same
 * numbers as the iPhone app's GameLayout.swift.
 *
 * - Under 600dp across: the phone layout, exactly as before. A tablet in split screen at half width gets this too.
 * - 600dp and up (a tablet, or a wide window): one column, at most 680dp across, with the board grown to a top size of 680dp.
 * - 600dp and up and wider than tall (a tablet sideways): the board on the left; the number, message, path and buttons in
 *   a panel on the right.
 */
class GameLayout(width: Dp, height: Dp) {
    val wide = width >= WIDE_FROM
    val sideBySide = wide && width > height
    /** The most the board may take, each way. It still shrinks if there is less room than that. */
    val board: Dp
    /** The panel beside the board, sideways. */
    val panel: Dp
    /** The column's width when wide and upright; the board, gutter and panel together sideways; else the whole width. */
    val columnWidth: Dp

    init {
        when {
            !wide -> {
                board = (width - 32.dp).coerceAtLeast(0.dp)   // the phone layout: as wide as the screen, less its padding
                panel = 0.dp
                columnWidth = width
            }
            sideBySide -> {
                panel = (width * 0.34f).coerceIn(PANEL_MIN, PANEL_MAX)
                board = min(BOARD_MAX, min(width - SIDE * 2 - GUTTER - panel, height - SIDEWAYS_CHROME)).coerceAtLeast(BOARD_MIN)
                columnWidth = board + GUTTER + panel
            }
            else -> {
                panel = 0.dp
                columnWidth = min(width - 64.dp, BOARD_MAX)
                board = min(columnWidth, height - UPRIGHT_CHROME).coerceAtLeast(BOARD_MIN)
            }
        }
    }

    /** Text grows a little on a wide screen. */
    val textScale get() = if (wide) 1.2f else 1f
    /** The space between tiles, and around them. */
    val tileGap get() = if (wide) 16.dp else 10.dp
    val boardCorner get() = if (wide) 36.dp else 26.dp

    companion object {
        val WIDE_FROM = 600.dp
        val BOARD_MAX = 680.dp; val BOARD_MIN = 180.dp
        val PANEL_MIN = 340.dp; val PANEL_MAX = 440.dp
        val GUTTER = 40.dp; val SIDE = 24.dp
        /** What is above and below the board sideways: the header and the bottom padding. */
        val SIDEWAYS_CHROME = 84.dp
        /** What is above and below it upright: the header, the number and its meter, the message, the path and the buttons, at
         *  the wide sizes, with the gaps between them. Today's button (practice boards only) is not counted: the board
         *  shrinks to the room it is given. */
        val UPRIGHT_CHROME = 480.dp
    }
}

/** True when the app's window is 600dp or more across: the result shows as a card in the middle, pages keep a reading width. */
val LocalWide = compositionLocalOf { false }
