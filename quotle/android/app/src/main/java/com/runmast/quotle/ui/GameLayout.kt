package com.runmast.quotle.ui

import android.content.res.Configuration
import android.os.Build
import android.view.WindowManager
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlin.math.max
import kotlin.math.min

/**
 * The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md), the same
 * numbers as the iPhone and iPad app's GameLayout.swift.
 *
 * - Under 600dp across: the phone layout, exactly as before. A tablet in split screen at half width gets this too.
 * - 600dp and up (a tablet, or a wide window): one column, at most 720dp across, with the quote grown to a top size of 32.
 * - 600dp and up and wider than tall (a tablet sideways): the quote and what you know on the left, the list of people,
 *   always open, on the right.
 */
class GameLayout(width: Dp, height: Dp) {
    val wide = width >= WIDE_FROM
    val sideBySide = wide && width > height
    /** The paper's width: the column when upright, the left side when sideways. */
    val quoteWidth: Dp
    /** The list of people's width beside the quote. 0 when it opens on its own instead. */
    val peopleWidth: Dp
    /** The quote's type size, and the smaller one for a quote over 30 words. */
    val quoteSize: Float
    val longQuoteSize: Float
    /** Upright on a tall screen, the column starts a little lower, so it doesn't all hang from the top edge. */
    val topGap: Dp

    init {
        val w = width.value; val h = height.value
        val inside = w - 2 * MARGIN
        when {
            !wide -> { quoteWidth = (w - 32).dp; peopleWidth = 0.dp; topGap = 0.dp }
            sideBySide -> {
                val people = min(PEOPLE_MAX, max(PEOPLE_MIN, (inside - GAP) * 0.45f))
                peopleWidth = people.dp
                quoteWidth = min(QUOTE_PANE_MAX, inside - GAP - people).dp
                topGap = 0.dp
            }
            else -> {
                peopleWidth = 0.dp
                quoteWidth = min(COLUMN_MAX, inside).dp
                topGap = min(140f, max(0f, (h - 820) * 0.3f)).dp
            }
        }
        // About 40 letters of the italic serif fit a line when the paper is 20 times as wide as the type: easy to read.
        quoteSize = if (wide) min(32f, max(20f, quoteWidth.value / 20)) else 22f
        longQuoteSize = if (wide) quoteSize * 0.86f else 19f
    }

    fun quoteSize(words: Int) = if (words > 30) longQuoteSize else quoteSize

    companion object {
        val WIDE_FROM = 600.dp
        const val COLUMN_MAX = 720f
        const val GAP = 32f; const val MARGIN = 24f
        const val QUOTE_PANE_MAX = 640f; const val PEOPLE_MAX = 480f; const val PEOPLE_MIN = 280f
        /** All text but the quote grows this much on a wide screen. */
        const val TEXT = 1.15f
    }
}

/** True when the app's window is 600dp or more across: sheets show as a card in the middle, pages keep a reading width. */
val LocalWide = compositionLocalOf { false }

/** Text a little bigger on a wide screen. A dialog is its own window and starts from normal again, so it uses this too. */
@Composable
fun WideText(content: @Composable () -> Unit) {
    if (!LocalWide.current) { content(); return }
    val d = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(d.density, d.fontScale * GameLayout.TEXT), content = content)
}

/** What to call the thing in your hands. By the whole screen, not the window: a tablet in split screen is still a tablet. */
@Composable
fun deviceName(): String {
    val window = LocalConfiguration.current   // also reads this again when it changes (a foldable opening)
    val across = if (Build.VERSION.SDK_INT < 30) window.smallestScreenWidthDp.toFloat() else {
        val screen = LocalContext.current.getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds
        minOf(screen.width(), screen.height()) / LocalDensity.current.density
    }
    return if (across >= 600) "tablet" else "phone"
}

/** True while a hardware keyboard with letters is attached and open. */
@Composable
fun hasKeyboard(): Boolean = LocalConfiguration.current.let {
    it.keyboard == Configuration.KEYBOARD_QWERTY && it.hardKeyboardHidden != Configuration.HARDKEYBOARDHIDDEN_YES
}

/**
 * On a tablet, a card in the middle of the screen instead of a sheet stretched along the bottom. A tap outside, Back or
 * Escape puts it away. [tall]: always the full height (the list, which would otherwise jump about as you search).
 */
@Composable
fun CenterCard(tag: String, maxWidth: Dp, tall: Boolean, onClose: () -> Unit, content: @Composable BoxScope.() -> Unit) {
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { onClose() } }.systemBarsPadding().imePadding().padding(24.dp),
            contentAlignment = Alignment.Center) {
            Box(Modifier.widthIn(max = maxWidth).fillMaxWidth().then(if (tall) Modifier.fillMaxHeight(0.86f) else Modifier)
                .clip(RoundedCornerShape(28.dp)).background(Q.sheet).pointerInput(Unit) { detectTapGestures { } }.testTag(tag)) {
                WideText { content() }
            }
        }
    }
}
