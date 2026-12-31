package com.runmast.gameshelf.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.runmast.gameshelf.data.ShelfGame
import kotlinx.coroutines.delay

/**
 * Game Shelf's own look: the website's deep ink and violet (app/index.html's --bg-primary and --accent-purple), a wooden plank
 * for the shelf. The iPhone app's Theme.swift, color for color.
 */
object Palette {
    val ink = Color(0xFF0A0A0F)
    val card = Color(0xFF12121A)
    val line = Color(0xFF23232F)
    val raised = Color(0xFF1E1E2A)
    val violet = Color(0xFF667EEA)
    val lavender = Color(0xFF8B9BFF)
    val gold = Color(0xFFFFD700)
    val good = Color(0xFF48BB78)
    val bad = Color(0xFFF56565)
    val muted = Color(0xFF9A9AB0)
    val text = Color(0xFFF2F2F7)
    val plankTop = Color(0xFF6B4A2E)
    val plankBottom = Color(0xFF3D2919)
}

@Composable
fun ShelfTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Palette.violet, onPrimary = Color.White, secondary = Palette.lavender,
            background = Palette.ink, onBackground = Palette.text, surface = Palette.ink, onSurface = Palette.text,
            surfaceVariant = Palette.card, onSurfaceVariant = Palette.muted, surfaceContainer = Palette.card,
            surfaceContainerHigh = Palette.raised, surfaceContainerHighest = Palette.raised, outline = Palette.line,
            secondaryContainer = Palette.violet.copy(alpha = 0.35f), onSecondaryContainer = Color.White, error = Palette.bad,
        ),
        content = content,
    )
}

/** Marks the chosen row. */
fun Modifier.chosen(on: Boolean, radius: Dp = 16.dp) = if (on) border(2.dp, Palette.lavender, RoundedCornerShape(radius)) else this

/**
 * Something that opens over the list: a sheet from the bottom on a phone, a card in the middle of a wider window (Slate's
 * results card), not a sheet stretched along the bottom.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HubSheet(tag: String, onClose: () -> Unit, content: @Composable () -> Unit) {
    if (LocalLayout.current.wide) {
        val maxH = (LocalConfiguration.current.screenHeightDp * 0.9f).dp
        Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(Modifier.widthIn(max = 520.dp).fillMaxWidth(0.9f).heightIn(max = maxH).clip(RoundedCornerShape(28.dp))
                .background(Palette.ink).border(1.dp, Palette.line, RoundedCornerShape(28.dp)).padding(top = 20.dp).testTag(tag)) {
                // A plain box doesn't set the text color the way the phone's bottom sheet does.
                CompositionLocalProvider(LocalContentColor provides Palette.text) { content() }
            }
        }
    } else ModalBottomSheet(onClose, Modifier.testTag(tag), containerColor = Palette.ink) {
        // Android's dialog takes Escape and asks the sheet to cancel, and Compose's sheet ignores that. So the sheet listens
        // for the key itself, holding the focus so the key arrives.
        val keys = remember { FocusRequester() }
        LaunchedEffect(Unit) { runCatching { keys.requestFocus() } }
        Box(Modifier.onPreviewKeyEvent {
            (it.key == Key.Escape).also { esc -> if (esc && it.type == KeyEventType.KeyDown) onClose() }
        }.focusRequester(keys).focusTarget()) { content() }
    }
}

fun Modifier.card() = this
    .background(Palette.card, RoundedCornerShape(16.dp))
    .border(1.dp, Palette.line, RoundedCornerShape(16.dp))
    .padding(horizontal = 14.dp, vertical = 12.dp)

/** A game's square icon: its emoji on its color. */
@Composable
fun GameIcon(game: ShelfGame, size: Dp = 40.dp) {
    Box(Modifier.size(size).background(game.color, RoundedCornerShape(size * 0.27f)).clearAndSetSemantics {},
        contentAlignment = Alignment.Center) {
        Text(game.icon, fontSize = (size.value * 0.5f).sp)
    }
}

/** A big number with a label under it. */
@Composable
fun StatTile(value: String, label: String, modifier: Modifier = Modifier, highlight: Boolean = false) {
    Column(modifier
        .background(Palette.card, RoundedCornerShape(13.dp))
        .border(if (highlight) 2.dp else 1.dp, if (highlight) Palette.gold else Palette.line, RoundedCornerShape(13.dp))
        .padding(vertical = 10.dp)
        .semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 21.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        Text(label, fontSize = 11.sp, color = Palette.muted, maxLines = 1)
    }
}

/** A screen's big title. */
@Composable
fun BigTitle(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.semantics { contentDescription = text }, fontSize = 32.sp, fontWeight = FontWeight.Black)
}

/** Where a result came from: the game's app saved it, or it was pasted. */
@Composable
fun SourceTag(source: String) {
    val text = when (source) { "paste" -> "pasted"; "android-app", "ios-app" -> "from the app"; else -> "from the web" }
    Text(text, Modifier.border(1.dp, Palette.lavender.copy(alpha = 0.45f), RoundedCornerShape(5.dp)).padding(horizontal = 5.dp, vertical = 1.dp),
        fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = Palette.lavender)
}

@Composable
fun VioletButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, tag: String) {
    Button(onClick, modifier.testTag(tag), enabled = enabled,
        colors = ButtonDefaults.buttonColors(containerColor = Palette.violet, contentColor = Color.White)) {
        Text(text, fontWeight = FontWeight.Bold)
    }
}

@Composable
fun QuietButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, tag: String) {
    OutlinedButton(onClick, modifier.testTag(tag), enabled = enabled, border = BorderStroke(1.dp, Palette.line),
        colors = ButtonDefaults.outlinedButtonColors(containerColor = Palette.raised, contentColor = Palette.text)) {
        Text(text, fontWeight = FontWeight.Bold)
    }
}

/** A short message at the bottom of the screen, for what a tap did. Tap to dismiss; goes by itself after 3 seconds. */
@Composable
fun Toast(text: String?, onDone: () -> Unit, modifier: Modifier = Modifier) {
    AnimatedVisibility(text != null, modifier, enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
        Surface(onClick = onDone, modifier = Modifier.padding(horizontal = 24.dp).testTag("toast"), shape = RoundedCornerShape(50),
            color = Palette.raised, border = BorderStroke(1.dp, Palette.line)) {
            Text(text ?: "", Modifier.padding(horizontal = 18.dp, vertical = 12.dp), fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        }
    }
    LaunchedEffect(text) { if (text != null) { delay(3000); onDone() } }
}
