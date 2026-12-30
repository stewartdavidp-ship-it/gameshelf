package com.runmast.slate.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.zIndex
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.slate.engine.Cell
import com.runmast.slate.engine.Slate
import com.runmast.slate.engine.Spot
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Duration
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/** Debug builds only: the tap test breaks a control on purpose to prove it notices. */
object DebugSwitches { var broken: String? = null }

enum class MenuItem { HowTo, Practice, Mode, Reminder, Haptics, About }

@Composable
fun GameScreen(model: GameModel, onStats: () -> Unit, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit) {
    SlateBackground {
        BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding()) {
            val layout = GameLayout(maxWidth, maxHeight)
            if (layout.sideBySide) {
                // Sideways on a tablet: the board on the left, the scores and the keyboard on the right.
                Column(Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(bottom = 6.dp)) {
                    Header(model, layout, onStats, onTrophy, onMenu)
                    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(40.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            Board(model, layout.tile, Modifier.padding(start = layout.tile * 0.9f + layout.tile * 0.13f))
                        }
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            Column(Modifier.widthIn(max = 560.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                Pills(model, layout, Modifier)
                                if (model.isPractice) PracticeBar(model, Modifier.padding(top = 8.dp))
                                Footer(model, layout, Modifier.padding(top = 24.dp))
                            }
                        }
                    }
                }
            } else {
                // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
                Column(Modifier.fillMaxHeight().then(if (layout.wide) Modifier.width(layout.columnWidth) else Modifier.fillMaxWidth())
                    .align(Alignment.TopCenter).padding(horizontal = 16.dp).padding(bottom = 6.dp)) {
                    Header(model, layout, onStats, onTrophy, onMenu)
                    Pills(model, layout, Modifier.padding(top = 10.dp))
                    if (model.isPractice) PracticeBar(model, Modifier.padding(top = 8.dp))
                    Spacer(Modifier.weight(1f).heightIn(min = 8.dp))
                    Board(model, layout.tile, Modifier.align(Alignment.CenterHorizontally).padding(start = layout.tile * 0.9f + layout.tile * 0.13f))
                    Spacer(Modifier.weight(1f).heightIn(min = 8.dp))
                    Footer(model, layout, Modifier)
                }
            }
            ToastView(model.toast?.takeIf { it.detail == null }, Modifier.align(Alignment.TopCenter).padding(top = 4.dp))
            BigMessage(model.toast?.takeIf { it.detail != null }, Modifier.align(Alignment.Center))
            ChalkDust(model.celebrate)
        }
    }
}

@Composable
private fun Header(model: GameModel, layout: GameLayout, onStats: () -> Unit, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Text("SLATE", style = letterStyle((30 * layout.textScale).sp), color = SlateColors.chalk, letterSpacing = 4.sp)
            val day = model.game.day.date.format(DateTimeFormatter.ofPattern("MMM d", Locale.US)).uppercase()
            Text("$day · #${model.game.puzzleNumber}", fontSize = (12 * layout.textScale).sp, fontWeight = FontWeight.SemiBold,
                color = SlateColors.muted, letterSpacing = 1.5.sp)
        }
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CircleButton(if (model.streak > 0) "🔥" else "📊", "Statistics", "stats", onStats)
            CircleButton("🏆", "Leaderboards", "leaderboards", onTrophy)
            Box {
                var open by remember { mutableStateOf(false) }
                Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = if (open) 0.14f else 0.07f))
                    .clickable { if (DebugSwitches.broken != "menu") open = true }.semantics { contentDescription = "Menu" }.testTag("menu"),
                    contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.MoreVert, null, tint = Color(0xFFD0D5DA))
                }
                DropdownMenu(open, onDismissRequest = { open = false }) {
                    for ((text, tag, which) in listOf(Triple("How to play", "menu-how", MenuItem.HowTo),
                            Triple("Practice an earlier day", "menu-practice", MenuItem.Practice),
                            Triple("Easy / Hard", "menu-mode", MenuItem.Mode), Triple("Daily reminder", "menu-reminder", MenuItem.Reminder))) {
                        DropdownMenuItem(text = { Text(text) }, onClick = { open = false; onMenu(which) }, modifier = Modifier.testTag(tag))
                    }
                    DropdownMenuItem(text = { Text("Vibration") }, onClick = { onMenu(MenuItem.Haptics) },
                        trailingIcon = { Text(if (model.store.hapticsOn) "On" else "Off", color = SlateColors.gold) },
                        modifier = Modifier.testTag("menu-haptics"))
                    DropdownMenuItem(text = { Text("About Slate") }, onClick = { open = false; onMenu(MenuItem.About) }, modifier = Modifier.testTag("menu-about"))
                }
            }
        }
    }
}

@Composable
private fun CircleButton(glyph: String, label: String, tag: String, onClick: () -> Unit) {
    Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.07f)).clickable(onClick = onClick)
        .semantics { contentDescription = label; role = Role.Button }.testTag(tag), contentAlignment = Alignment.Center) {
        Text(glyph, fontSize = 17.sp)
    }
}

@Composable
private fun Pills(model: GameModel, layout: GameLayout, modifier: Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Pill("SCORE", "${model.game.score}", SlateColors.chalk, layout, Modifier.weight(1f))
        Pill("WORDS", "${model.game.wordsCompleted}/8", SlateColors.chalk, layout, Modifier.weight(1f))
        Pill("WORD COST", "${model.game.consonantCount}", SlateColors.gold, layout, Modifier.weight(1f))
    }
}

@Composable
private fun Pill(title: String, value: String, color: Color, layout: GameLayout, modifier: Modifier) {
    Column(modifier.clip(RoundedCornerShape(14.dp)).background(SlateColors.card).padding(vertical = 6.dp)
        .semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, fontSize = (10.5f * layout.textScale).sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = SlateColors.muted)
        Text(value, fontSize = (21 * layout.textScale).sp, fontWeight = FontWeight.ExtraBold, color = color)
    }
}

@Composable
private fun PracticeBar(model: GameModel, modifier: Modifier) {
    Row(modifier.fillMaxWidth().card().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("🕘  Practice · doesn't count", color = SlateColors.gold, fontSize = 14.sp, modifier = Modifier.weight(1f))
        Text("Back to today", color = SlateColors.gold, fontWeight = FontWeight.Bold, fontSize = 14.sp,
            modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { model.backToToday() }.padding(4.dp).testTag("back-to-today"))
    }
}

// The board

@Composable
private fun Board(model: GameModel, tile: Dp, modifier: Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(tile * 0.13f)) {
        for (r in 0 until Slate.WORD_COUNT) BoardRow(model, r, tile)
    }
}

@Composable
private fun BoardRow(model: GameModel, row: Int, tile: Dp) {
    val game = model.game
    val flash = model.flash[row]
    val shake = remember { Animatable(0f) }
    LaunchedEffect(flash) {
        if (flash == GameModel.Flash.wrong || flash == GameModel.Flash.notAWord) {
            for (x in listOf(10f, -8f, 6f, -4f, 0f)) shake.animateTo(x, tween(70))
        }
    }
    Row(Modifier.graphicsLayer { translationX = shake.value }, horizontalArrangement = Arrangement.spacedBy(tile * 0.13f),
        verticalAlignment = Alignment.CenterVertically) {
        for (c in 0 until Slate.WORD_LENGTH) {
            val spot = Spot(row, c)
            val cell = game.cells[row][c]
            Tile(cell, tile, selected = model.selected == spot, flash = flash, delayMs = model.appearDelay[spot] ?: 0,
                modifier = Modifier
                    .clickable { model.tap(spot) }
                    .semantics {
                        contentDescription = label(row, c, cell)
                        selected = model.selected == spot
                        if (game.canSelect(spot)) role = Role.Button
                    }
                    .testTag("tile-$row-$c"))
        }
        Box(Modifier.width(tile * 0.9f), contentAlignment = Alignment.Center) {
            val s = game.rowScores[row]
            when {
                s != null -> Text("✓ $s", color = SlateColors.good, fontWeight = FontWeight.Bold, fontSize = (tile.value * 0.3f).sp)
                game.over && !game.won -> Text("✗", color = SlateColors.bad, fontWeight = FontWeight.Bold, fontSize = (tile.value * 0.32f).sp)
                model.selected?.row == row -> Text("now", color = SlateColors.gold, fontWeight = FontWeight.Bold, fontSize = (tile.value * 0.28f).sp)
            }
        }
    }
}

private fun label(row: Int, c: Int, cell: Cell): String {
    val pos = "Word ${row + 1}, letter ${c + 1}"
    return when (cell.kind) {
        Cell.Kind.empty -> "$pos, blank"
        Cell.Kind.guess -> "$pos, your ${cell.letter}"
        else -> "$pos, ${cell.letter}"
    }
}

@Composable
fun Tile(cell: Cell, size: Dp, selected: Boolean = false, flash: GameModel.Flash? = null, delayMs: Long = 0, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(size * 0.22f)
    val shown = remember { Animatable(1f) }
    var lastLetter by remember { mutableStateOf(cell.letter) }
    LaunchedEffect(cell.letter) {
        if (cell.letter.isNotEmpty() && cell.letter != lastLetter) {
            shown.snapTo(0f); delay(delayMs); shown.animateTo(1f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow))
        }
        lastLetter = cell.letter
    }
    val pop by animateFloatAsState(if (flash == GameModel.Flash.right) 1.08f else 1f, spring(dampingRatio = 0.55f), label = "pop")
    val recessed = cell.kind == Cell.Kind.empty
    val fill: Brush = when (flash) {
        GameModel.Flash.right -> Brush.verticalGradient(listOf(SlateColors.sage, SlateColors.sage))
        GameModel.Flash.wrong -> Brush.verticalGradient(listOf(SlateColors.bad.copy(alpha = 0.85f), SlateColors.bad.copy(alpha = 0.85f)))
        GameModel.Flash.notAWord -> Brush.verticalGradient(listOf(SlateColors.warn, SlateColors.warn))
        null -> when (cell.kind) {
            Cell.Kind.vowel -> Brush.verticalGradient(listOf(SlateColors.sage, SlateColors.sageDeep))
            Cell.Kind.empty -> Brush.verticalGradient(listOf(if (selected) SlateColors.gold.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.28f),
                if (selected) SlateColors.gold.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.28f)))
            Cell.Kind.guess -> Brush.verticalGradient(listOf(SlateColors.tile, SlateColors.tileDeep))
            Cell.Kind.fixed -> Brush.verticalGradient(listOf(Color(0xFF55637A), SlateColors.free))
            Cell.Kind.solved -> Brush.verticalGradient(listOf(Color(0xFF434B57), SlateColors.tileDeep))
            Cell.Kind.failed -> Brush.verticalGradient(listOf(SlateColors.bad.copy(alpha = 0.35f), SlateColors.bad.copy(alpha = 0.35f)))
        }
    }
    val text = when (cell.kind) {
        Cell.Kind.fixed -> Color(0xFFCFE3F5)
        Cell.Kind.solved -> Color.White
        Cell.Kind.failed -> SlateColors.chalk.copy(alpha = 0.8f)
        Cell.Kind.guess -> SlateColors.gold.copy(alpha = 0.95f)
        else -> SlateColors.chalk
    }
    Box(modifier.size(size).scale(pop)
        .drawBehind { if (!recessed) drawRoundRect(Color.Black.copy(alpha = 0.45f), topLeft = Offset(0f, 2.dp.toPx()),
            cornerRadius = CornerRadius(size.toPx() * 0.22f)) }
        .clip(shape).background(fill)
        .border(if (selected) 2.5.dp else 1.dp, if (selected) SlateColors.gold else if (recessed) Color.Black.copy(alpha = 0.35f) else Color.White.copy(alpha = 0.13f), shape),
        contentAlignment = Alignment.Center) {
        Text(cell.letter, style = letterStyle((size.value * 0.5f).sp), color = text,
            modifier = Modifier.graphicsLayer { val v = shown.value; alpha = v; scaleX = 1.35f - 0.35f * v; scaleY = 1.35f - 0.35f * v })
    }
}

// The footer: the keyboard, or the finished game's summary

@Composable
private fun Footer(model: GameModel, layout: GameLayout, modifier: Modifier) {
    if (model.game.over) {
        Column(modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (model.game.won) "Solved · score ${model.game.score}" else "Not this time", fontSize = (18 * layout.textScale).sp,
                fontWeight = FontWeight.Bold, color = SlateColors.chalk)
            if (!model.isPractice) Countdown()
            GoldButton("See results", Modifier.then(if (layout.wide) Modifier.widthIn(max = 420.dp) else Modifier).testTag("see-results")) { model.showFinish = true }
        }
    } else {
        Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            // Both hints are laid out, one of them invisible, so the space is the taller one's: on a narrow phone one wraps to
            // a third line, and swapping them moved the board up and down on every tap.
            Box(Modifier.fillMaxWidth()) {
                for ((hint, shown) in listOf(
                        "Tap a square, then a letter. A wrong real word adds 1.\nHold a letter for a clue: it shows in every word." to (model.selected == null),
                        "Tap a letter to fill the gold square. A wrong real word adds 1.\nHold a letter for a clue: it shows in every word." to (model.selected != null))) {
                    Text(hint, fontSize = (13 * layout.textScale).sp, color = SlateColors.muted, textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().alpha(if (shown) 1f else 0f).then(if (shown) Modifier else Modifier.clearAndSetSemantics {}))
                }
            }
            Keyboard(model, layout.key, layout.keyGap)
        }
    }
}

@Composable
fun GoldButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().heightIn(min = 52.dp).clip(RoundedCornerShape(16.dp))
        .background(Brush.verticalGradient(listOf(SlateColors.gold, SlateColors.goldDeep))).clickable(onClick = onClick)
        .semantics { role = Role.Button }, contentAlignment = Alignment.Center) {
        Text(text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, color = SlateColors.onGold)
    }
}

@Composable
fun Countdown() {
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) { while (true) { delay(1000); now = LocalDateTime.now() } }
    val s = Duration.between(now, now.toLocalDate().plusDays(1).atStartOfDay()).seconds
    Text("Next Slate in ${s / 3600}h ${s % 3600 / 60}m ${s % 60}s", fontSize = 14.sp, color = SlateColors.muted, modifier = Modifier.testTag("countdown"))
}

private val keyRows = listOf("BCDFGHJ", "KLMNPQR", "STVWXYZ")

@Composable
private fun Keyboard(model: GameModel, key: Dp, gap: Dp) {
    Column(verticalArrangement = Arrangement.spacedBy(gap + 1.dp)) {
        for (row in keyRows) Row(horizontalArrangement = Arrangement.spacedBy(gap)) {
            for (l in row) Key(l, key, used = !model.game.canPlace(l), model)
        }
    }
}

/** One key for both moves: tap to put the letter in the gold square (free), hold to show it in every word (+1). */
@Composable
private fun Key(letter: Char, size: Dp, used: Boolean, model: GameModel) {
    val scope = rememberCoroutineScope()
    var pressing by remember { mutableStateOf(false) }
    val progress = remember { Animatable(0f) }
    val holdMs = 550L
    Box(
        Modifier
            .zIndex(if (pressing) 1f else 0f)
            .size(size, size * 0.98f)
            .graphicsLayer { alpha = if (used) 0.32f else 1f; translationY = if (pressing) 1.dp.toPx() else 0f }
            .pointerInput(letter, used) {
                awaitEachGesture {
                    awaitFirstDown()
                    var ring: Job? = null
                    if (!used) ring = scope.launch {
                        delay(120)
                        pressing = true
                        launch { progress.snapTo(0f); progress.animateTo(1f, tween((holdMs - 120).toInt(), easing = LinearEasing)) }
                        for (step in 1..2) { delay((holdMs - 120) / 3); model.haptics.charge(step) }
                    }
                    val up = withTimeoutOrNull(holdMs) { waitForUpOrCancellation() }
                    ring?.cancel(); pressing = false; scope.launch { progress.snapTo(0f) }
                    if (up != null) {
                        up.consume(); model.tapKey(letter)
                    } else {
                        model.holdKey(letter)
                        waitForUpOrCancellation()
                    }
                }
            }
            .semantics {
                contentDescription = letter.toString()
                role = Role.Button
                stateDescription = if (used) "used" else ""
                onClick { model.tapKey(letter); true }
                onLongClick("Show everywhere, plus 1") { model.holdKey(letter); true }
            }
            .testTag("key-$letter"),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.fillMaxSize()
            .drawBehind { if (!pressing) drawRoundRect(Color.Black.copy(alpha = 0.5f), topLeft = Offset(0f, 2.dp.toPx()), cornerRadius = CornerRadius((size * 0.19f).toPx())) }
            .clip(RoundedCornerShape(size * 0.19f))
            .background(Brush.verticalGradient(if (pressing) listOf(SlateColors.gold, SlateColors.goldDeep) else listOf(Color(0xFF3A444D), Color(0xFF30383F)))))
        Canvas(Modifier.fillMaxSize()) {
            // The ring sits just outside the key (a negative padding would crash Compose).
            val o = 3.dp.toPx()
            if (pressing) drawRoundRect(SlateColors.gold, topLeft = Offset(-o, -o), size = Size(this.size.width + 2 * o, this.size.height + 2 * o),
                cornerRadius = CornerRadius(12.dp.toPx()), style = Stroke(3.dp.toPx(), cap = StrokeCap.Round), alpha = progress.value)
        }
        Text(letter.toString(), fontSize = (size.value * 0.42f).sp, fontWeight = FontWeight.ExtraBold,
            color = if (pressing) Color(0xFF29240F) else Color(0xFFF0F0F0))
        if (pressing) {
            Box(Modifier.wrapContentSize(unbounded = true).offset(y = -(size + 10.dp))) {
                Text("Show $letter everywhere · +1", fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = SlateColors.onGold,
                    modifier = Modifier.clip(CircleShape).background(SlateColors.gold).padding(horizontal = 12.dp, vertical = 8.dp))
            }
        }
    }
}

@Composable
private fun ToastView(toast: GameModel.Toast?, modifier: Modifier) {
    AnimatedVisibility(toast != null, modifier, enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut()) {
        val t = toast ?: return@AnimatedVisibility
        Text(t.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            color = when (t.tone) { GameModel.Toast.Tone.bad -> Color(0xFFFFD9D1); GameModel.Toast.Tone.good -> SlateColors.good; else -> SlateColors.chalk },
            modifier = Modifier.clip(CircleShape).background(Color(0xF0262D34)).border(1.dp, Color.White.copy(alpha = 0.1f), CircleShape)
                .padding(horizontal = 16.dp, vertical = 10.dp).testTag("toast"))
    }
}

/** A checked word that was wrong: a big card over the board, so a made-up word (free) and a wrong real word (+1) read
 *  differently at a glance. It never takes taps. */
@Composable
private fun BigMessage(toast: GameModel.Toast?, modifier: Modifier) {
    AnimatedVisibility(toast != null, modifier, enter = scaleIn(initialScale = 0.85f) + fadeIn(), exit = fadeOut()) {
        val t = toast ?: return@AnimatedVisibility
        val costs = t.tone == GameModel.Toast.Tone.bad
        val shape = RoundedCornerShape(22.dp)
        Column(
            Modifier.padding(horizontal = 24.dp).widthIn(max = 340.dp).shadow(18.dp, shape).clip(shape)
                .background(Color(0xF51A1F24)).border(3.dp, if (costs) SlateColors.bad else SlateColors.warn, shape)
                .padding(horizontal = 30.dp, vertical = 22.dp).testTag("toast"),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(t.text, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = SlateColors.chalk, textAlign = TextAlign.Center)
            Text(t.detail ?: "", fontSize = 19.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                color = if (costs) Color(0xFFFFA89E) else SlateColors.gold)
        }
    }
}

/** Chalk dust that bursts across the screen on a win. */
@Composable
private fun ChalkDust(trigger: Int) {
    val t = remember { Animatable(2.3f) }
    LaunchedEffect(trigger) { if (trigger > 0) { t.snapTo(0f); t.animateTo(2.2f, tween(2200, easing = LinearEasing)) } }
    if (t.value >= 2.2f) return
    Canvas(Modifier.fillMaxSize()) {
        val rng = Random(trigger * 977)
        val origin = Offset(size.width / 2, size.height * 0.42f)
        val time = t.value
        repeat(140) {
            val angle = rng.nextDouble(0.0, 6.283)
            val speed = 120 + rng.nextInt(520)
            val s0 = 2 + rng.nextInt(5)
            val gold = rng.nextInt(4) == 0
            val x = origin.x + cos(angle).toFloat() * speed * time * density / 2
            val y = origin.y + sin(angle).toFloat() * speed * time * density / 2 + 260 * time * time * density / 2
            drawCircle((if (gold) SlateColors.gold else SlateColors.chalk).copy(alpha = max(0f, 1 - time / 2.2f)), s0 * density / 2, Offset(x, y))
        }
    }
}
