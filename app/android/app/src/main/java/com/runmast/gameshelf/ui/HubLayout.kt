package com.runmast.gameshelf.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/**
 * The hub's sizes, from the width of the window it's drawn in (docs/tablet-pattern.md): never "is this a tablet?", so split
 * screen, foldables and a half-width window all get the right layout without asking. The iPhone app's HubLayout.swift, with
 * the same numbers; Android's tabs move to a rail on the left, so the space beside the rail is what the panes share.
 *
 * - Under 600dp: the phone layout, exactly as before.
 * - 600dp and up: the tabs are a rail. One centered column, at most 640dp across, until there's room for two panes.
 * - 720dp and up beside the rail (every 10-inch tablet, upright or sideways): the list beside what's chosen in it.
 */
data class HubLayout(val width: Dp) {
    val wide get() = width >= WIDE_FROM
    /** The space beside the rail, or all of it on a phone. */
    val content get() = if (wide) width - RAIL else width
    val twoPanes get() = wide && content >= TWO_PANES_FROM
    /** The list pane's width when there are two. */
    val listWidth get() = (content.value * LIST_SHARE).roundToInt().dp.coerceIn(LIST_MIN, LIST_MAX)
    /** The widest a list's content gets, or null to fill its space (a phone, or the list pane). */
    val listMax get() = if (wide && !twoPanes) COLUMN_MAX else null
    /** The same for a page: a reading width, over the list or beside it. */
    val pageMax get() = when { twoPanes -> DETAIL_MAX; wide -> COLUMN_MAX; else -> null }
    /** Side padding that keeps a full-width list to the centered column. */
    val listPadding get() = 16.dp + (listMax?.let { ((content - it) / 2).coerceAtLeast(0.dp) } ?: 0.dp)

    /** How many columns of at least [min] fit on a page beside the list; one everywhere else. */
    fun columns(min: Dp): Int {
        if (!twoPanes) return 1
        val room = minOf(DETAIL_MAX, content - listWidth) - 40.dp
        return ((room + 12.dp) / (min + 12.dp)).toInt().coerceAtLeast(1)
    }

    companion object {
        val WIDE_FROM = 600.dp; val TWO_PANES_FROM = 720.dp; val RAIL = 80.dp
        val LIST_MIN = 340.dp; val LIST_MAX = 420.dp; const val LIST_SHARE = 0.42f
        val COLUMN_MAX = 640.dp; val DETAIL_MAX = 720.dp
    }
}

val LocalLayout = compositionLocalOf { HubLayout(390.dp) }
/** The row to mark: what the right pane shows, or where the keyboard is on a one-pane screen. */
val LocalChosen = compositionLocalOf<HubPage?> { null }

/** Keeps content to a reading width, in the middle of the space. */
fun Modifier.reading(max: Dp?) = if (max == null) this else fillMaxWidth().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = max).fillMaxWidth()

/** What this device is called in a sentence. */
@Composable
fun deviceName() = if (LocalConfiguration.current.smallestScreenWidthDp >= 600) "tablet" else "phone"
