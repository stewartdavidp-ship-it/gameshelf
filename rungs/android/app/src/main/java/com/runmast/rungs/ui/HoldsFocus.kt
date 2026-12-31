package com.runmast.rungs.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged

/**
 * Around the board, so something on it always has the focus. Without that, Android spends the first Return, Space or arrow
 * after a touch on choosing something to focus, and MainActivity.dispatchKeyEvent never gets it (found in Quotle and Word
 * Boxing, whose fix this is). It draws nothing, and screen readers don't see it.
 */
@Composable
fun HoldsFocus(content: @Composable () -> Unit) {
    val me = remember { FocusRequester() }
    var held by remember { mutableStateOf(false) }
    LaunchedEffect(held) { if (!held) runCatching { me.requestFocus() } }
    Box(Modifier.focusRequester(me).onFocusChanged { held = it.hasFocus }.focusTarget()) { content() }
}
