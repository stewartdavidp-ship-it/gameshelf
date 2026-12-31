package com.runmast.wordboxing.ui

import android.view.KeyEvent
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged

/**
 * A hardware keyboard (a tablet's, mostly). The activity hears every key and hands it to the match screen in front, if there
 * is one: picking, planning and the fight set [target]. A question or card is its own window, so nothing is typed under it,
 * and the name fields are on other screens, so they keep their keys.
 */
object HardwareKeys {
    sealed interface Key {
        data class Letter(val c: Char) : Key
        data object Erase : Key
        data object Enter : Key
        data object Escape : Key
        data object Up : Key
        data object Down : Key
    }

    /** The match screen in front. Returns false for a key that means nothing to it. */
    var target: ((Key) -> Boolean)? = null

    fun key(code: Int): Key? = when (code) {
        in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> Key.Letter('A' + (code - KeyEvent.KEYCODE_A))
        KeyEvent.KEYCODE_DEL, KeyEvent.KEYCODE_FORWARD_DEL -> Key.Erase
        KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> Key.Enter
        KeyEvent.KEYCODE_ESCAPE -> Key.Escape
        KeyEvent.KEYCODE_DPAD_UP -> Key.Up
        KeyEvent.KEYCODE_DPAD_DOWN -> Key.Down
        else -> null
    }

    /** What a key means while picking a word or planning three. The same rules are in the iPhone app's KeyCatcher.swift. */
    sealed interface Entry {
        data class Type(val c: Char) : Entry
        data object Erase : Entry
        data object Submit : Entry
        data object RowUp : Entry
        data object RowDown : Entry
        data object Nothing : Entry
    }

    fun entry(key: Key, ready: Boolean): Entry = when (key) {
        is Key.Letter -> Entry.Type(key.c)
        Key.Erase -> Entry.Erase
        Key.Enter -> if (ready) Entry.Submit else Entry.Nothing
        Key.Up -> Entry.RowUp
        Key.Down -> Entry.RowDown
        Key.Escape -> Entry.Nothing
    }

    /**
     * And in the fight. A letter jabs, or fills a blank once the knockout is open. Enter opens the knockout, and throws it once
     * every blank is filled; Escape closes it. Nothing happens out of turn, or for a letter whose key is off.
     */
    sealed interface Fight {
        data class Jab(val c: Char) : Fight
        data class Fill(val c: Char) : Fight
        data object Erase : Fight
        data object Open : Fight
        data object Throw : Fight
        data object Close : Fight
        data object Nothing : Fight
    }

    fun fight(key: Key, myTurn: Boolean, solving: Boolean, full: Boolean, keyOff: (Char) -> Boolean): Fight = when {
        !myTurn -> Fight.Nothing
        key is Key.Letter -> if (solving) Fight.Fill(key.c) else if (keyOff(key.c)) Fight.Nothing else Fight.Jab(key.c)
        key == Key.Erase && solving -> Fight.Erase
        key == Key.Enter -> if (!solving) Fight.Open else if (full) Fight.Throw else Fight.Nothing
        key == Key.Escape && solving -> Fight.Close
        else -> Fight.Nothing
    }
}

/** While this is on screen, hardware keys come here. */
@Composable
fun OnHardwareKey(onKey: (HardwareKeys.Key) -> Boolean) {
    val latest by rememberUpdatedState(onKey)
    DisposableEffect(Unit) {
        val mine: (HardwareKeys.Key) -> Boolean = { latest(it) }
        HardwareKeys.target = mine
        onDispose { if (HardwareKeys.target === mine) HardwareKeys.target = null }
    }
}

/**
 * Around a screen that hears hardware keys, so something on it always has the focus. Without that, Android spends the first
 * Return after a touch on choosing something to focus, and the app never gets it. It draws nothing, and screen readers don't
 * see it.
 */
@Composable
fun HoldsFocus(content: @Composable () -> Unit) {
    val me = remember { FocusRequester() }
    var held by remember { mutableStateOf(false) }
    LaunchedEffect(held) { if (!held) runCatching { me.requestFocus() } }
    Box(Modifier.focusRequester(me).onFocusChanged { held = it.hasFocus }.focusTarget()) { content() }
}
