package com.runmast.wordboxing.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.wordboxing.engine.Corner
import com.runmast.wordboxing.engine.Rules
import com.runmast.wordboxing.engine.Words
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.sin

/** The ring ropes: red, white and blue lines under the title. */
@Composable
fun Ropes(modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().alpha(0.5f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        for (c in listOf(WB.red, Color(0xFFECECEC), WB.blue)) Box(Modifier.fillMaxWidth().height(3.dp).background(c))
    }
}

enum class TileLook { blank, plain, hit, free, mine, damaged, entry, wrong }

/** A letter tile: a weighted piece with a darker lip underneath. */
@Composable
fun Tile(letter: Char?, look: TileLook, size: Dp = 60.dp, points: Int? = null, ring: Boolean = false, modifier: Modifier = Modifier) {
    val (top, bottom) = when (look) {
        TileLook.hit -> WB.goldTop to WB.goldBottom
        TileLook.free -> Color(0xFF5B6577) to Color(0xFF454E5E)
        TileLook.mine -> Color(0xFF3A1F24) to Color(0xFF2A171B)
        TileLook.damaged -> Color(0xFF7A2A30) to Color(0xFF5A1D22)
        TileLook.entry -> Color(0xFF33363F) to Color(0xFF262931)
        TileLook.wrong -> Color(0xFF4A2226) to Color(0xFF351A1D)
        else -> WB.tileTop to WB.tileBottom
    }
    val ink = when (look) {
        TileLook.hit -> WB.goldInk
        TileLook.free -> Color(0xFFE9EEF7)
        TileLook.mine -> Color(0xFFF3C9CB)
        TileLook.damaged -> Color.White
        else -> WB.ink
    }
    val lip = when (look) { TileLook.hit -> Color(0xFF8A5A12); TileLook.damaged -> Color(0xFF2A0C0F); else -> Color(0xFF0C0D10) }
    val border = when (look) {
        TileLook.damaged -> WB.red.copy(alpha = 0.7f)
        TileLook.entry -> WB.gold.copy(alpha = 0.7f)
        TileLook.wrong -> WB.red.copy(alpha = 0.8f)
        TileLook.hit -> Color.White.copy(alpha = 0.4f)
        else -> Color.White.copy(alpha = 0.08f)
    }
    val r = size * 0.23f
    val shape = RoundedCornerShape(r)
    Box(modifier.size(size, size * 1.13f)) {
        Box(Modifier.size(size).offset(y = size * 0.06f).clip(shape).background(lip))
        Box(
            Modifier.size(size).clip(shape).background(Brush.verticalGradient(listOf(top, bottom)))
                .border(if (look == TileLook.damaged) 2.dp else 1.dp, border, shape),
            contentAlignment = Alignment.Center,
        ) {
            if (letter != null) Text(letter.toString(), color = ink, fontSize = (size.value * 0.5f).sp, fontWeight = FontWeight.Black)
            if (points != null && letter != null) {
                Text("$points", color = ink.copy(alpha = 0.6f), fontSize = (size.value * 0.18f).sp, fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(end = size * 0.09f, bottom = size * 0.04f))
            }
        }
        if (ring) Box(Modifier.size(size).border(3.dp, WB.goldTop.copy(alpha = 0.6f), RoundedCornerShape(r + 4.dp)))
    }
}

/** A row of tiles for a word, with a shake when [shake] changes. */
@Composable
fun TileRow(letters: List<Char?>, looks: List<TileLook>, size: Dp = 60.dp, points: Boolean = false, shake: Int = 0, tag: String = "tiles",
            describe: (Int) -> String = { letters[it]?.toString() ?: "blank" }) {
    val x = remember { Animatable(0f) }
    LaunchedEffect(shake) { if (shake > 0) { x.snapTo(0f); x.animateTo(1f, tween(400, easing = LinearEasing)); x.snapTo(0f) } }
    Row(Modifier.graphicsLayer { translationX = 9.dp.toPx() * sin(x.value * PI.toFloat() * 4) }.testTag(tag),
        horizontalArrangement = Arrangement.spacedBy(size * 0.13f)) {
        letters.forEachIndexed { i, l ->
            Tile(l, looks.getOrElse(i) { TileLook.plain }, size, if (points) l?.let { Words.shared.points[it] } else null,
                modifier = Modifier.testTag("$tag-$i").semantics { contentDescription = describe(i) })
        }
    }
}

enum class ButtonStyle { gold, plain, red }

/** The big gold button, and its quiet partners. */
@Composable
fun BigButton(title: String, tag: String, modifier: Modifier = Modifier, style: ButtonStyle = ButtonStyle.gold, enabled: Boolean = true,
              onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    val bg = when (style) {
        ButtonStyle.gold -> Brush.verticalGradient(listOf(WB.goldTop, WB.goldBottom))
        ButtonStyle.plain -> Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.08f), Color.White.copy(alpha = 0.08f)))
        ButtonStyle.red -> Brush.horizontalGradient(listOf(WB.red.copy(alpha = 0.45f), WB.red.copy(alpha = 0.2f)))
    }
    Box(
        modifier.fillMaxWidth().height(56.dp).alpha(if (enabled) 1f else 0.45f).clip(shape).background(bg)
            .then(if (style == ButtonStyle.red) Modifier.border(1.dp, WB.red.copy(alpha = 0.7f), shape) else Modifier)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(title, style = WB.text(17.sp, FontWeight.ExtraBold), color = if (style == ButtonStyle.gold) WB.goldInk else WB.ink)
    }
}

/** A card on the home screen. */
@Composable
fun ChoiceCard(icon: String, title: String, detail: String, tint: Color, tag: String, hot: Boolean = false, chip: String? = null,
               onClick: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    val bg = if (hot) Brush.linearGradient(listOf(WB.red.copy(alpha = 0.28f), WB.red.copy(alpha = 0.08f)))
             else Brush.linearGradient(listOf(WB.card, WB.card))
    Row(
        Modifier.fillMaxWidth().clip(shape).background(bg).border(1.dp, if (hot) WB.red.copy(alpha = 0.45f) else WB.cardLine, shape)
            .clickable(role = Role.Button, onClick = onClick).testTag(tag).padding(horizontal = 18.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(46.dp).clip(RoundedCornerShape(14.dp)).background(tint.copy(alpha = 0.22f)), contentAlignment = Alignment.Center) {
            Text(icon, fontSize = 24.sp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, style = WB.text(18.sp, FontWeight.ExtraBold), color = WB.ink)
                if (chip != null) Text(chip, style = WB.label(), color = WB.gold,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(WB.gold.copy(alpha = 0.15f)).padding(horizontal = 7.dp, vertical = 3.dp))
            }
            Text(detail, style = WB.text(13.sp), color = WB.muted)
        }
        Text("›", fontSize = 22.sp, color = WB.muted, fontWeight = FontWeight.Bold)
    }
}

/** The back button every pushed screen uses. */
@Composable
fun BackButton(title: String = "Back", tag: String = "back", onClick: () -> Unit) {
    Row(
        Modifier.clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = onClick).testTag(tag)
            .padding(vertical = 10.dp, horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = null, tint = WB.ink, modifier = Modifier.size(20.dp))
        Text(title, style = WB.text(16.sp, FontWeight.SemiBold), color = WB.ink)
    }
}

/** Two corners' names and round wins, across the top of a fight. */
@Composable
fun CornerBar(red: String, blue: String, redWins: Int, blueWins: Int, round: Int, turn: Corner?) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        CornerSide(Corner.red, red, redWins, turn == Corner.red, Modifier.weight(1f))
        Text("ROUND $round", style = WB.label(12.sp), color = WB.muted, modifier = Modifier.testTag("round-label"))
        CornerSide(Corner.blue, blue, blueWins, turn == Corner.blue, Modifier.weight(1f))
    }
}

@Composable
private fun CornerSide(c: Corner, name: String, wins: Int, turn: Boolean, modifier: Modifier) {
    val dots = @Composable {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            repeat(Rules.WINS_NEEDED) { i ->
                Box(Modifier.size(14.dp).clip(CircleShape).background(if (i < wins) WB.corner(c) else Color.Transparent)
                    .border(2.dp, if (i < wins) WB.corner(c) else Color.White.copy(alpha = 0.3f), CircleShape))
            }
        }
    }
    val label = @Composable {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(12.dp).clip(CircleShape).background(WB.corner(c)).border(if (turn) 2.dp else 0.dp, Color.White, CircleShape))
            Text(name, style = WB.text(15.sp, FontWeight.ExtraBold), color = WB.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
    Row(modifier.testTag("${c.name}-wins-$wins"), horizontalArrangement = Arrangement.spacedBy(8.dp, if (c == Corner.red) Alignment.Start else Alignment.End),
        verticalAlignment = Alignment.CenterVertically) {
        if (c == Corner.red) { label(); dots() } else { dots(); label() }
    }
}

enum class KeyState { normal, got, missed, off }

/** The letter keyboard. Picking a word, each key shows its points; fighting, each key shows what that letter did. */
@Composable
fun LetterKeyboard(showPoints: Boolean = false, state: (Char) -> KeyState = { KeyState.normal }, onDelete: (() -> Unit)? = null,
                   enabled: Boolean = true, onKey: (Char) -> Unit) {
    val rows = listOf("QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM")
    val layout = LocalGameLayout.current
    BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = if (layout.wide) 0.dp else 6.dp)) {
        val w = if (layout.wide) layout.key else minOf(38.dp, (maxWidth - 5.dp * 9 - 8.dp) / 10)
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(layout.rowGap), horizontalAlignment = Alignment.CenterHorizontally) {
            rows.forEachIndexed { i, row ->
                Row(horizontalArrangement = Arrangement.spacedBy(layout.keyGap)) {
                    for (ch in row) Key(ch, w, layout, showPoints, state(ch), enabled, onKey)
                    if (i == 2 && onDelete != null) {
                        Box(Modifier.size(w * 1.5f + layout.keyGap, layout.keyHeight).clip(RoundedCornerShape(9.dp)).background(WB.key.copy(alpha = 0.7f))
                            .clickable(enabled = enabled, role = Role.Button) { onDelete() }.testTag("key-delete")
                            .semantics { contentDescription = "Delete" }, contentAlignment = Alignment.Center) {
                            Text("⌫", fontSize = if (layout.wide) 24.sp else 18.sp, color = WB.ink)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Key(ch: Char, w: Dp, layout: GameLayout, showPoints: Boolean, s: KeyState, enabled: Boolean, onKey: (Char) -> Unit) {
    val bg = when (s) { KeyState.normal -> WB.key; KeyState.got -> WB.keyGot; else -> WB.keyUsed }
    val fg = when (s) { KeyState.normal -> WB.ink; KeyState.got -> Color(0xFFFFE9A8); else -> Color(0xFF4D525C) }
    // A letter already showing in their word (landed, or shared from the start) can't be jabbed again: jabbing it would waste
    // the turn or be refused.
    val usable = enabled && s == KeyState.normal
    Box(
        Modifier.size(w, layout.keyHeight).shadow(if (s == KeyState.normal) 1.dp else 0.dp, RoundedCornerShape(9.dp)).clip(RoundedCornerShape(9.dp))
            .background(bg).clickable(enabled = usable, role = Role.Button) { onKey(ch) }.testTag("key-$ch")
            .semantics { contentDescription = if (s == KeyState.normal) "$ch" else "$ch, ${s.name}" },
    ) {
        Text(ch.toString(), color = fg, fontSize = if (layout.wide) 26.sp else 19.sp, fontWeight = FontWeight.Bold, modifier = Modifier.align(Alignment.Center))
        if (showPoints) Words.shared.points[ch]?.let {
            Text("$it", color = fg.copy(alpha = 0.6f), fontSize = if (layout.wide) 12.sp else 8.5.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.align(Alignment.TopEnd).padding(top = if (layout.wide) 3.dp else 2.dp, end = if (layout.wide) 7.dp else 4.dp))
        }
    }
}

/**
 * Hold to do something that can't be undone (throw the knockout, reveal a word in Pass & Play): the bar fills over [ms], then
 * [onDone]. Letting go early does nothing. TalkBack users get a plain "activate" action.
 */
@Composable
fun HoldBar(label: String, color: Color, tag: String, enabled: Boolean = true, ms: Int = 800, icon: String? = null,
            onStart: () -> Unit = {}, onCancel: () -> Unit = {}, onDone: () -> Unit) {
    val progress = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val done by rememberUpdatedState(onDone)
    val shape = RoundedCornerShape(20.dp)
    Box(
        Modifier.fillMaxWidth().height(60.dp).alpha(if (enabled) 1f else 0.4f).clip(shape).background(color.copy(alpha = 0.22f))
            .drawBehind {
                drawRoundRect(color, size = Size(size.width * progress.value, size.height), cornerRadius = CornerRadius(20.dp.toPx()))
            }
            .border(1.dp, color.copy(alpha = 0.7f), shape)
            .testTag(tag)
            .semantics {
                role = Role.Button
                contentDescription = label
                if (enabled) onClick(label) { done(); true } else disabled()
            }
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                detectTapGestures(onPress = {
                    var finished = false
                    onStart()
                    val job: Job = scope.launch {
                        progress.animateTo(1f, tween(ms, easing = LinearEasing))
                        finished = true
                        progress.snapTo(0f)
                        done()
                    }
                    tryAwaitRelease()
                    if (!finished) { job.cancel(); onCancel(); scope.launch { progress.animateTo(0f, tween(200)) } }
                })
            },
        contentAlignment = Alignment.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (icon != null) Text(icon, fontSize = 22.sp)
            Text(label, style = WB.text(15.sp, FontWeight.Black), color = WB.ink, textAlign = TextAlign.Center)
        }
    }
}

/** A small panel: a big gold value over a label. */
@Composable
fun Stat(value: String, label: String, tag: String, modifier: Modifier = Modifier, small: Boolean = false) {
    val scale = LocalGameLayout.current.textScale
    Column(modifier.heightIn(min = if (scale > 1f) 72.dp else 58.dp).clip(RoundedCornerShape(14.dp)).background(Color.White.copy(alpha = 0.05f)).padding(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Text(value, style = WB.text(((if (small) 17 else 26) * scale).sp, FontWeight.Black), color = WB.gold, maxLines = 1,
            modifier = Modifier.testTag(tag))
        // Two lines where it doesn't fit on one (most phones), so it never loses its last word.
        Text(label, style = WB.label((10 * scale).sp), color = WB.muted, textAlign = TextAlign.Center, maxLines = 2, modifier = Modifier.testTag("$tag-label"))
    }
}
