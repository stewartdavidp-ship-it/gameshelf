package com.runmast.rungs.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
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
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.runmast.rungs.engine.Puzzle
import com.runmast.rungs.engine.Rungs
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Duration
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/** Debug builds only: the tap test breaks a control on purpose to prove it notices. */
object DebugSwitches { var broken: String? = null }

enum class MenuItem { HowTo, Past, Stats, Leaderboards, Achievements, Haptics, Reminder, Tutorial, About }

@Composable
fun GameScreen(model: GameModel, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit) {
    NightBackground {
        BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding()) {
            val layout = GameLayout(maxWidth, maxHeight)
            if (layout.sideBySide) {
                // Sideways on a tablet: the ladder on the left; the tries, words and buttons on the right.
                Column(Modifier.fillMaxSize().padding(horizontal = 24.dp).padding(bottom = 16.dp)) {
                    Header(model, layout, onTrophy, onMenu)
                    Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(GameLayout.GUTTER.dp)) {
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            Ladder(model, layout, Modifier.widthIn(max = GameLayout.PANE_MAX.dp).fillMaxSize())
                        }
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            Column(Modifier.widthIn(max = GameLayout.PANE_MAX.dp).fillMaxWidth()) {
                                Meta(model, layout, Modifier)
                                TopLine(model, layout)
                                if (model.isPractice || model.isTutorial) ModeBar(model, Modifier.padding(top = 14.dp))
                                NoteLine(model, layout)
                                Pool(model, layout, Modifier.padding(top = 14.dp))
                                Footer(model, layout, Modifier.padding(top = 22.dp))
                            }
                        }
                    }
                }
            } else {
                // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
                val column = if (layout.wide) Modifier.width(layout.columnWidth) else Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                Column(Modifier.align(Alignment.TopCenter).fillMaxHeight().then(column).padding(bottom = if (layout.wide) 16.dp else 6.dp)) {
                    Header(model, layout, onTrophy, onMenu)
                    Meta(model, layout, Modifier.padding(top = 10.dp))
                    TopLine(model, layout)
                    if (model.isPractice || model.isTutorial) ModeBar(model, Modifier.padding(top = 8.dp))
                    Ladder(model, layout, Modifier.weight(1f).fillMaxWidth().padding(top = 10.dp))
                    NoteLine(model, layout)
                    Pool(model, layout, Modifier.padding(top = if (layout.wide) 12.dp else 6.dp))
                    Footer(model, layout, Modifier.padding(top = if (layout.wide) 20.dp else 12.dp))
                }
            }
            ToastView(model.toast, Modifier.align(Alignment.TopCenter).padding(top = 64.dp, start = 20.dp, end = 20.dp))
            Sparks(model.celebrate, layout.ladderX)
            PeekCard(model.peek, if (layout.wide) 340.dp else 240.dp, Modifier.align(Alignment.Center))
        }
    }
}

// The top

@Composable
private fun Header(model: GameModel, layout: GameLayout, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Text("Rungs", fontFamily = TitleFont, fontWeight = FontWeight.Bold, fontSize = (32 * layout.textScale).sp, color = RungsColors.cream)
            Text(subtitle(model), fontSize = (12 * layout.textScale).sp, fontWeight = FontWeight.SemiBold, color = RungsColors.muted, letterSpacing = 1.5.sp)
        }
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            HintButton(model)
            CircleButton("🏆", "Leaderboards", "leaderboards", onTrophy)
            Box {
                var open by remember { mutableStateOf(false) }
                Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = if (open) 0.14f else 0.07f))
                    .clickable { if (DebugSwitches.broken != "menu") open = true }.semantics { contentDescription = "Menu" }.testTag("menu"),
                    contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.MoreVert, null, tint = Color(0xFFD6D6D6))
                }
                DropdownMenu(open, onDismissRequest = { open = false }) {
                    fun item(text: String, tag: String, which: MenuItem) =
                        @Composable { DropdownMenuItem(text = { Text(text) }, onClick = { open = false; onMenu(which) }, modifier = Modifier.testTag(tag)) }
                    item("How to play", "menu-how", MenuItem.HowTo)()
                    item("Past climbs", "menu-past", MenuItem.Past)()
                    item("Statistics", "menu-stats", MenuItem.Stats)()
                    item("Leaderboards", "menu-leaderboards", MenuItem.Leaderboards)()
                    item("Achievements", "menu-achievements", MenuItem.Achievements)()
                    HorizontalDivider()
                    DropdownMenuItem(text = { Text("Vibration") }, onClick = { onMenu(MenuItem.Haptics) },
                        trailingIcon = { Text(if (model.store.hapticsOn) "On" else "Off", color = RungsColors.gold) },
                        modifier = Modifier.testTag("menu-haptics"))
                    item("Daily reminder", "menu-reminder", MenuItem.Reminder)()
                    HorizontalDivider()
                    item("Replay the tutorial", "menu-tutorial", MenuItem.Tutorial)()
                    item("About Rungs", "menu-about", MenuItem.About)()
                }
            }
        }
    }
}

private fun subtitle(model: GameModel): String {
    if (model.isTutorial) return "PRACTICE LADDER"
    val date = model.game.day.date.format(DateTimeFormatter.ofPattern("MMM d", Locale.US)).uppercase()
    return if (model.isPractice) "PRACTICE · $date · #${model.game.puzzleNumber}" else "$date · #${model.game.puzzleNumber}"
}

@Composable
private fun CircleButton(glyph: String, label: String, tag: String, onClick: () -> Unit) {
    Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.07f)).clickable(onClick = onClick)
        .semantics { contentDescription = label; role = Role.Button }.testTag(tag), contentAlignment = Alignment.Center) {
        Text(glyph, fontSize = 17.sp)
    }
}

/** The 💡 button: hold it until the ring fills to see how today's ladder hides. A tap only explains. */
@Composable
private fun HintButton(model: GameModel) {
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    val used = model.game.hintUsed
    val current by rememberUpdatedState(model)
    fun explain() {
        val m = current
        if (m.game.over) return
        m.say(if (m.game.hintUsed) "💡 ${m.game.puzzle.hintText}" else "Hold 💡 to see how today's ladder hides. It marks your result with 💡.",
            GameModel.Toast.Tone.info)
    }
    Box(
        Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.07f))
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown()
                    val m = current
                    var charging: Job? = null
                    if (!m.game.hintUsed && !m.game.over) charging = scope.launch {
                        launch { progress.snapTo(0f); progress.animateTo(1f, tween(800, easing = LinearEasing)) }
                        for (s in 0 until 3) { delay(260); m.haptics.charge(s) }
                    }
                    val up = withTimeoutOrNull(800) { waitForUpOrCancellation() }
                    charging?.cancel()
                    scope.launch { progress.snapTo(0f) }
                    if (up != null) { up.consume(); explain() }
                    else { if (!m.game.hintUsed && !m.game.over) m.useHint() else explain(); waitForUpOrCancellation() }
                }
            }
            .semantics {
                contentDescription = if (used) "Hint: ${model.game.puzzle.hintText}" else "Hint. Hold to see how today's ladder hides"
                role = Role.Button
                onClick { explain(); true }
                onLongClick("Show the hint") { current.useHint(); true }
            }
            .testTag("hint"),
        contentAlignment = Alignment.Center,
    ) {
        Text(if (used) "💡" else "💡", fontSize = 17.sp, modifier = Modifier.graphicsLayer { alpha = if (used) 1f else 0.75f })
        Canvas(Modifier.fillMaxSize().padding(1.5.dp)) {
            if (progress.value > 0f) drawArc(RungsColors.gold, -90f, 360f * progress.value, false, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
        }
    }
}

@Composable
private fun Meta(model: GameModel, layout: GameLayout, modifier: Modifier) {
    val g = model.game
    Row(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.testTag("tries"), verticalAlignment = Alignment.CenterVertically) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (i in 0 until Rungs.MAX_ATTEMPTS) {
                val now = i == g.attemptsUsed && !g.over
                val fill = when { i < g.attemptsUsed -> RungsColors.badText.copy(alpha = 0.85f); g.won && i == g.attemptsUsed -> RungsColors.goodText; else -> Color.Transparent }
                Box(Modifier.size((11 * layout.textScale).dp).clip(CircleShape).background(fill)
                    .border(1.5.dp, if (now) RungsColors.gold else Color.White.copy(alpha = 0.3f), CircleShape))
            }
        }
        Text(triesText(model), fontSize = (13 * layout.textScale).sp, fontWeight = FontWeight.Medium, color = RungsColors.muted, textAlign = TextAlign.Center,
            modifier = Modifier.weight(1f))
        Text(if (g.puzzle.difficulty == "tutorial") "PRACTICE" else g.puzzle.difficulty.uppercase(), fontSize = (11.5f * layout.textScale).sp, fontWeight = FontWeight.Bold,
            letterSpacing = 1.sp, color = RungsColors.gold,
            modifier = Modifier.clip(CircleShape).background(RungsColors.gold.copy(alpha = 0.12f)).padding(horizontal = 9.dp, vertical = 3.dp))
    }
}

private fun triesText(model: GameModel): String {
    val g = model.game
    if (g.won) return "Climbed in ${g.tries}"
    if (g.over) return "Out of tries"
    return if (g.attemptsUsed == 0) "4 tries" else "${g.triesLeft} ${if (g.triesLeft == 1) "try" else "tries"} left"
}

/** Today's hint, or the ladder's name once it's found. */
@Composable
private fun TopLine(model: GameModel, layout: GameLayout) {
    val g = model.game
    if (g.ladderFound && !g.over) {
        Text("✓ Ladder: ${g.puzzle.stackName}", fontSize = (14 * layout.textScale).sp, fontWeight = FontWeight.SemiBold, color = RungsColors.keyGlow,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp).testTag("ladder-found"), textAlign = TextAlign.Center)
    } else if (g.hintUsed && !g.over) {
        Text("💡 ${g.puzzle.hintText}", fontSize = (13.5f * layout.textScale).sp, color = RungsColors.cream.copy(alpha = 0.9f), textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp).card().padding(horizontal = 12.dp, vertical = 8.dp).testTag("hint-line"))
    }
}

@Composable
private fun ModeBar(model: GameModel, modifier: Modifier) {
    Row(modifier.fillMaxWidth().card().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(if (model.isTutorial) "🎓  Practice · pair each size with a word" else "🕘  Practice · doesn't count",
            color = RungsColors.gold, fontSize = 14.sp, modifier = Modifier.weight(1f))
        Text(if (model.isTutorial) "Skip" else "Back to today", color = RungsColors.gold, fontWeight = FontWeight.Bold, fontSize = 14.sp,
            modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { model.backToToday() }.padding(4.dp).testTag("back-to-today"))
    }
}

// The ladder: two rails and four rungs, least at the bottom. Drag a rung up or down to reorder it, swipe it sideways to take
// it apart, tap it to flip its words.

@Composable
private fun Ladder(model: GameModel, layout: GameLayout, modifier: Modifier) {
    BoxWithConstraints(modifier) {
        val (rungHeight, gap) = layout.rungs(maxHeight)
        val pitch = rungHeight + gap
        val density = LocalDensity.current
        var dragging by remember { mutableStateOf<Int?>(null) }
        var horizontal by remember { mutableStateOf(false) }
        var offset by remember { mutableStateOf(Offset.Zero) }
        var target by remember { mutableStateOf<Int?>(null) }
        val current by rememberUpdatedState(model)

        Box(Modifier.fillMaxWidth().height(pitch * 4 - gap + 24.dp).align(Alignment.Center)) {
            // The rails.
            Row(Modifier.matchParentSize().padding(horizontal = 2.dp)) {
                Rail(); Spacer(Modifier.weight(1f)); Rail()
            }
            Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(gap)) {
                for (i in (Rungs.RUNG_COUNT - 1) downTo 0) {
                    val lifted = dragging == i
                    Box(Modifier.zIndex(if (lifted) 2f else 0f)
                        .graphicsLayer { if (lifted) { translationX = offset.x; translationY = offset.y } }
                        .pointerInput(i, pitch) {
                            detectDragGestures(
                                onDragStart = {
                                    val m = current
                                    if (m.game.rungs[i] != null && !m.game.over && !m.busy) {
                                        dragging = i; offset = Offset.Zero; target = i; horizontal = false; m.haptics.select()
                                    }
                                },
                                onDragEnd = {
                                    val m = current
                                    if (dragging == i) {
                                        val swipe = with(density) { 90.dp.toPx() }
                                        if (horizontal) { if (abs(offset.x) > swipe) m.takeApart(i) }
                                        else target?.let { if (it != i) m.move(i, it) }
                                    }
                                    dragging = null; offset = Offset.Zero; target = null
                                },
                                onDragCancel = { dragging = null; offset = Offset.Zero; target = null },
                                onDrag = { change, amount ->
                                    if (dragging != i) return@detectDragGestures
                                    change.consume()
                                    if (offset == Offset.Zero) horizontal = abs(amount.x) > abs(amount.y)
                                    offset = if (horizontal) Offset(offset.x + amount.x, 0f) else Offset(0f, offset.y + amount.y)
                                    if (!horizontal) {
                                        val filled = current.game.filledCount
                                        val step = with(density) { pitch.toPx() }
                                        val t = (i + (-offset.y / step).roundToInt()).coerceIn(0, max(0, filled - 1))
                                        if (t != target) { target = t; current.passed() }
                                    }
                                },
                            )
                        }) {
                        Rung(model, layout, i, rungHeight, lifted)
                    }
                }
            }
            // On a tablet the two words sit clear of the rungs, as on the iPad.
            val labelOut = if (layout.wide) 14.dp else 0.dp
            // "MOST" at the top rail, "LEAST" at the bottom: rungs always climb from least to most.
            Text("MOST", fontSize = (9.5f * layout.textScale).sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = RungsColors.muted.copy(alpha = 0.8f),
                modifier = Modifier.align(Alignment.TopCenter).offset(y = -labelOut).clearAndSetSemantics {})
            Text("LEAST", fontSize = (9.5f * layout.textScale).sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = RungsColors.muted.copy(alpha = 0.8f),
                modifier = Modifier.align(Alignment.BottomCenter).offset(y = labelOut).clearAndSetSemantics {})
        }
    }
}

@Composable
private fun Rail() {
    Box(Modifier.width(13.dp).fillMaxHeight().clip(RoundedCornerShape(7.dp))
        .background(Brush.horizontalGradient(listOf(RungsColors.woodDeep, RungsColors.rail, RungsColors.wood))))
}

private enum class RungStyle { wood, good, bad }

@Composable
private fun Rung(model: GameModel, layout: GameLayout, i: Int, height: Dp, lifted: Boolean) {
    val g = model.game
    val pair = g.rungs[i]
    if (pair == null) {
        val next = g.rungs.indexOfFirst { it == null } == i && !g.over
        Box(Modifier.fillMaxWidth().height(height)
            .drawBehind {
                drawRoundRect(RungsColors.cream.copy(alpha = if (next) 0.22f else 0.1f), cornerRadius = CornerRadius(14.dp.toPx()),
                    style = Stroke(2.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))))
            }
            .semantics { contentDescription = "Empty rung ${i + 1}" }.testTag("rung-$i-empty"),
            contentAlignment = Alignment.Center) {
            if (next) Text(if (g.filledCount == 0) "FIRST PAIR LANDS HERE" else "NEXT PAIR LANDS HERE", fontSize = (11 * layout.textScale).sp,
                fontWeight = FontWeight.SemiBold, letterSpacing = 1.4.sp, color = RungsColors.muted.copy(alpha = 0.8f))
        }
        return
    }
    val pi = g.puzzle.pairIndex(pair)
    val lit = g.pairsFound && pi != null
    val mark = g.mark(i)
    val flash = model.flash[i]
    val style = when {
        flash == GameModel.Flash.wrong -> RungStyle.bad
        flash == GameModel.Flash.right || lit -> RungStyle.good
        mark == false -> RungStyle.bad
        else -> RungStyle.wood
    }
    val (top, bottom, edge) = when (style) {
        RungStyle.wood -> Triple(RungsColors.wood, RungsColors.woodDeep, RungsColors.woodEdge)
        RungStyle.good -> Triple(RungsColors.good, RungsColors.goodDeep, Color(0xFF1C3B2B))
        RungStyle.bad -> Triple(RungsColors.bad, RungsColors.badDeep, Color(0xFF3B1A14))
    }
    val glow = model.light == i
    val scale by animateFloatAsState(if (lifted) 1.035f else 1f, spring(), label = "lift")
    val shake = remember { Animatable(0f) }
    val cracks = model.cracks[i] ?: 0
    LaunchedEffect(cracks) {
        if (cracks > 0) for (x in listOf(8f, -8f, 6f, -6f, 3f, 0f)) shake.animateTo(x, tween(55))
    }
    val size = min(layout.rungFontMax, max(15f, height.value * 0.27f)).sp
    val words = pair.joinToString(" ") { g.puzzle.word(it) }
    val outlined = model.cursor == GameModel.Cursor.Rung(i)
    val where = when (i) { 0 -> "Bottom rung"; 3 -> "Top rung"; else -> "Rung ${i + 1}" }
    val state = if (lit || mark == true) "pair holds" else if (mark == false) "cracked" else ""
    Box(
        Modifier.fillMaxWidth().height(height)
            .graphicsLayer { scaleX = scale; scaleY = scale; translationX = shake.value * density }
            .drawBehind {
                val r = CornerRadius(14.dp.toPx())
                drawRoundRect(edge, topLeft = Offset(0f, 3.dp.toPx()), cornerRadius = r)
                drawRoundRect(Brush.verticalGradient(listOf(top, bottom)), cornerRadius = r)
                drawRoundRect(Color.White.copy(alpha = 0.12f), cornerRadius = r, style = Stroke(1.dp.toPx()))
                if (glow || lifted) drawRoundRect(RungsColors.gold, cornerRadius = r, style = Stroke(2.5.dp.toPx()))
            }
            .keyboardOutline(outlined, 14.dp)
            .clickable(onClickLabel = "Flip the words") { model.flip(i) }
            .semantics {
                contentDescription = "$where: $words"
                stateDescription = if (outlined) "outlined" else state
                role = Role.Button
                customActions = buildList {
                    if (i < g.filledCount - 1) add(CustomAccessibilityAction("Move up") { model.move(i, i + 1); true })
                    if (i > 0) add(CustomAccessibilityAction("Move down") { model.move(i, i - 1); true })
                    add(CustomAccessibilityAction("Take apart") { model.takeApart(i); true })
                }
            }
            .testTag("rung-$i"),
        contentAlignment = Alignment.Center,
    ) {
        Row(Modifier.padding(horizontal = 30.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (lit && pi != null) {
                val runs = g.puzzle.phrase(pi, lit = true)
                // Shown in the puzzle's own word order, so the phrase reads right.
                for (k in g.puzzle.pairs[pi].indices) PhraseText(runs[k], size, Modifier.weight(1f, fill = false))
            } else {
                WordText(g.puzzle.word(pair[0]), size, Modifier.weight(1f, fill = false))
                Text("·", fontSize = size * 0.8f, fontWeight = FontWeight.Medium, color = RungsColors.gold.copy(alpha = 0.7f))
                WordText(g.puzzle.word(pair[1]), size, Modifier.weight(1f, fill = false))
            }
        }
        if (mark != null && !lit) {
            Text(if (mark) "✓" else "✗", fontSize = 15.sp, fontWeight = FontWeight.Black,
                color = if (mark) RungsColors.goodText else RungsColors.badText, modifier = Modifier.align(Alignment.CenterEnd).padding(end = 12.dp))
        }
    }
}

/** A word that shrinks to fit its space, like the website's long words. */
@Composable
fun WordText(text: String, size: TextUnit, modifier: Modifier = Modifier, color: Color = RungsColors.cream) {
    var fit by remember(text, size) { mutableStateOf(size) }
    Text(text, fontSize = fit, fontWeight = FontWeight.ExtraBold, letterSpacing = 0.4.sp, color = color, maxLines = 1, softWrap = false,
        overflow = TextOverflow.Clip, modifier = modifier,
        onTextLayout = { if (it.hasVisualOverflow && fit.value > size.value * 0.5f) fit = fit * 0.92f })
}

/** A word with its lit part (the ladder's step) in gold, the website's phraseHTML. */
@Composable
fun PhraseText(runs: List<Puzzle.Run>, size: TextUnit, modifier: Modifier = Modifier) {
    var fit by remember(runs, size) { mutableStateOf(size) }
    Text(buildAnnotatedString {
        for (r in runs) withStyle(SpanStyle(color = if (r.lit) RungsColors.keyGlow else RungsColors.cream)) { append(r.text) }
    }, fontSize = fit, fontWeight = FontWeight.ExtraBold, letterSpacing = 0.4.sp, maxLines = 1, softWrap = false, overflow = TextOverflow.Clip,
        modifier = modifier, onTextLayout = { if (it.hasVisualOverflow && fit.value > size.value * 0.5f) fit = fit * 0.92f })
}

// The bottom

@Composable
private fun NoteLine(model: GameModel, layout: GameLayout) {
    val g = model.game
    val guide = when {
        g.over -> if (g.won) "Climbed. See you tomorrow." else "Out of tries. Here's how it climbs."
        g.full -> "Drag a rung to reorder, least at the bottom. Then Climb."
        model.selected != null -> "Now tap its partner."
        g.filledCount == 0 && model.isTutorial -> "Tap SMALL, then TALK: small talk. Or drag one onto the other."
        g.puzzle.hasPictures -> "Drag a picture onto its partner, or tap two. Hold a picture to see it bigger."
        else -> "Drag a word onto its partner, or tap two. Tap a rung to flip it, swipe to take it apart."
    }
    val text = model.note ?: guide
    Text(text, fontSize = (13 * layout.textScale).sp, color = if (model.note == null) RungsColors.muted else RungsColors.cream, textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().heightIn(min = 34.dp).padding(top = 8.dp).testTag("note"))
}

/** The eight words, dealt in the website's order. A word that's on a rung leaves an empty slot. */
@Composable
private fun Pool(model: GameModel, layout: GameLayout, modifier: Modifier) {
    val g = model.game
    val bounds = remember { mutableStateMapOf<Int, Rect>() }
    var dragging by remember { mutableStateOf<Int?>(null) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var over by remember { mutableStateOf<Int?>(null) }
    val current by rememberUpdatedState(model)
    val gap = layout.tileGap
    val col = (layout.wordsWidth - gap * 3) / 4
    Column(modifier, verticalArrangement = Arrangement.spacedBy(gap)) {
        for (row in g.dealt.chunked(4)) Row(horizontalArrangement = Arrangement.spacedBy(gap)) {
            for (id in row) {
                if (id in g.stacked) {
                    Box(Modifier.width(col).height(layout.tile).drawBehind {
                        drawRoundRect(Color.White.copy(alpha = 0.08f), cornerRadius = CornerRadius(12.dp.toPx()),
                            style = Stroke(1.5.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))))
                    }.clearAndSetSemantics {})
                    continue
                }
                val picked = model.selected == id
                val target = over == id
                val lifted = dragging == id
                val outlined = model.cursor == GameModel.Cursor.Word(id)
                val word = g.puzzle.word(id)
                val picture = g.puzzle.isPicture(id)
                Box(
                    Modifier.width(col).height(layout.tile)
                        .zIndex(if (lifted) 3f else 0f)
                        .onGloballyPositioned { bounds[id] = it.boundsInRoot() }
                        .graphicsLayer {
                            if (lifted) { translationX = offset.x; translationY = offset.y; rotationZ = -3f }
                            val s = if (lifted) 1.08f else if (target) 1.05f else 1f
                            scaleX = s; scaleY = s
                        }
                        .keyboardOutline(outlined, 12.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Brush.verticalGradient(if (picked) listOf(RungsColors.gold, RungsColors.goldDeep) else listOf(RungsColors.tile, RungsColors.tileDeep)))
                        .border(if (target) 2.5.dp else 1.dp, if (target) RungsColors.keyGlow else Color.White.copy(alpha = 0.08f), RoundedCornerShape(12.dp))
                        .then(if (picture) Modifier.holdToPeek(word) { current } else Modifier)
                        .clickable { model.tapWord(id) }
                        .pointerInput(id) {
                            detectDragGestures(
                                onDragStart = {
                                    val m = current
                                    if (!m.game.over && !m.busy && id in m.game.free) { dragging = id; offset = Offset.Zero; m.pickedUp(id) }
                                },
                                onDrag = { change, amount ->
                                    if (dragging != id) return@detectDragGestures
                                    change.consume()
                                    offset += amount
                                    val home = bounds[id] ?: return@detectDragGestures
                                    val at = home.center + offset
                                    val hit = bounds.entries.firstOrNull { (k, r) -> k != id && k in current.game.free && r.contains(at) }?.key
                                    if (hit != over) { over = hit; if (hit != null) current.haptics.select() }
                                },
                                onDragEnd = {
                                    val onto = over
                                    over = null; dragging = null; offset = Offset.Zero
                                    if (onto != null) current.drop(id, onto)
                                },
                                onDragCancel = { over = null; dragging = null; offset = Offset.Zero },
                            )
                        }
                        .semantics { contentDescription = word; role = Role.Button; selected = picked; if (outlined) stateDescription = "outlined" }
                        .testTag("word-$word"),
                    contentAlignment = Alignment.Center,
                ) {
                    WordText(word, (if (picture) layout.pictureFont else layout.wordFont).sp, Modifier.padding(horizontal = 6.dp), color = if (picked) RungsColors.ink else RungsColors.cream)
                }
            }
        }
    }
}

@Composable
private fun Footer(model: GameModel, layout: GameLayout, modifier: Modifier) {
    val g = model.game
    if (g.over) {
        Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (g.counts) Countdown()
            if (model.isTutorial) GoldButton("Play today's puzzle →", Modifier.testTag("play-today"), height = layout.button) { model.backToToday() }
            else GoldButton("See results", Modifier.testTag("see-results"), height = layout.button) { model.showFinish = true }
        }
    } else {
        Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            val canReset = g.filledCount > 0 && !model.busy
            Box(Modifier.size(64.dp, layout.button).clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.07f))
                .graphicsLayer { alpha = if (g.filledCount == 0) 0.4f else 1f }
                .clickable(enabled = canReset) { model.resetBoard() }
                .semantics { contentDescription = "Take every rung apart"; role = Role.Button; if (!canReset) disabled() }
                .testTag("reset"), contentAlignment = Alignment.Center) {
                Text("↺", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = RungsColors.cream)
            }
            if (g.canGuessLadder) {
                Box(Modifier.size(64.dp, layout.button).clip(RoundedCornerShape(16.dp)).background(RungsColors.gold.copy(alpha = 0.14f))
                    .clickable { model.showLadderQuestion = true }
                    .semantics { contentDescription = "Name the ladder"; role = Role.Button }.testTag("name-ladder"),
                    contentAlignment = Alignment.Center) {
                    Text("?", fontSize = 22.sp, fontWeight = FontWeight.Black, color = RungsColors.keyGlow)
                }
            }
            GoldButton("Climb ↑", Modifier.weight(1f).testTag("climb"), enabled = g.canClimb && !model.busy, height = layout.button) { model.climb() }
        }
    }
}

@Composable
fun GoldButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, height: Dp = 52.dp, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().heightIn(min = height).clip(RoundedCornerShape(16.dp))
        .background(Brush.verticalGradient(listOf(RungsColors.gold, RungsColors.goldDeep)))
        .graphicsLayer { alpha = if (enabled) 1f else 0.45f }
        .clickable(enabled = enabled, onClick = onClick)
        .semantics { role = Role.Button; if (!enabled) disabled() }, contentAlignment = Alignment.Center) {
        Text(text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, color = RungsColors.ink)
    }
}

@Composable
fun Countdown() {
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) { while (true) { delay(1000); now = LocalDateTime.now() } }
    val s = Duration.between(now, now.toLocalDate().plusDays(1).atStartOfDay()).seconds
    Text("Next Rungs in ${s / 3600}h ${s % 3600 / 60}m ${s % 60}s", fontSize = 14.sp, color = RungsColors.muted, modifier = Modifier.testTag("countdown"))
}

@Composable
private fun ToastView(toast: GameModel.Toast?, modifier: Modifier) {
    // Below the header, and never in the way of a tap (the iPhone tap test's lesson): a toast has no click handling.
    AnimatedVisibility(toast != null, modifier, enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut()) {
        val t = toast ?: return@AnimatedVisibility
        Text(t.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
            color = when (t.tone) { GameModel.Toast.Tone.bad -> RungsColors.badText; GameModel.Toast.Tone.good -> RungsColors.goodText; else -> RungsColors.cream },
            modifier = Modifier.clip(RoundedCornerShape(22.dp)).background(Color(0xF0262530)).border(1.dp, Color.White.copy(alpha = 0.1f), RoundedCornerShape(22.dp))
                .padding(horizontal = 16.dp, vertical = 10.dp).testTag("toast"))
    }
}

/** Gold sparks that burst up from the top of the ladder on a win. */
@Composable
private fun Sparks(trigger: Int, x: Float) {
    val t = remember { Animatable(2.1f) }
    LaunchedEffect(trigger) { if (trigger > 0) { t.snapTo(0f); t.animateTo(2f, tween(2000, easing = LinearEasing)) } }
    if (t.value >= 2f) return
    Canvas(Modifier.fillMaxSize()) {
        val rng = Random(trigger * 977)
        val origin = Offset(size.width * x, size.height * 0.2f)
        val time = t.value
        repeat(120) {
            val angle = -Math.PI / 2 + (rng.nextDouble() * 3 - 1.5)
            val speed = 140 + rng.nextInt(420)
            val r = 1.5f + rng.nextInt(4)
            val warm = rng.nextInt(3) == 0
            val px = origin.x + cos(angle).toFloat() * speed * time * density / 2
            val py = origin.y + sin(angle).toFloat() * speed * time * density / 2 + 300 * time * time * density / 2
            drawCircle((if (warm) RungsColors.keyGlow else RungsColors.gold).copy(alpha = max(0f, 1 - time / 2f)), r * density / 2, Offset(px, py))
        }
    }
}

/**
 * Hold a picture still for a moment to see it big. Lifting puts it away without picking the tile; moving puts it
 * away and lets the drag carry on. It watches the touch on the way in and takes nothing but that last lift.
 */
private fun Modifier.holdToPeek(picture: String, model: () -> GameModel): Modifier = pointerInput(picture) {
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
        fun moved(p: Offset) = (p - down.position).getDistance() > viewConfiguration.touchSlop
        val early = withTimeoutOrNull(350) {
            while (true) {
                val c = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
                if (!c.pressed || moved(c.position)) break
            }
            true
        }
        if (early != null) return@awaitEachGesture
        val m = model()
        m.peek = picture
        m.haptics.select()
        while (true) {
            val c = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
            if (!c.pressed) { c.consume(); break }
            if (moved(c.position)) break
        }
        m.peek = null
    }
}

/** Where a hardware keyboard is: a gold ring just outside the tile or rung. Nothing shows until a key is used. */
private fun Modifier.keyboardOutline(on: Boolean, corner: Dp): Modifier = if (!on) this else drawWithContent {
    drawContent()
    val out = 4.5.dp.toPx()
    drawRoundRect(RungsColors.keyGlow, topLeft = Offset(-out, -out), size = Size(size.width + out * 2, size.height + out * 2),
        cornerRadius = CornerRadius(corner.toPx() + out), style = Stroke(3.dp.toPx()))
}

/** A held picture, shown big in the middle of the screen. It never takes touches: the finger stays on its tile. */
@Composable
private fun PeekCard(picture: String?, side: Dp, modifier: Modifier) {
    var last by remember { mutableStateOf("") }
    if (picture != null) last = picture
    val size = with(LocalDensity.current) { (side * (140f / 240f)).toSp() }
    AnimatedVisibility(picture != null, modifier, enter = fadeIn(tween(120)) + scaleIn(tween(160), initialScale = 0.6f), exit = fadeOut(tween(100))) {
        Box(
            Modifier.size(side).clip(RoundedCornerShape(28.dp))
                .background(Brush.verticalGradient(listOf(RungsColors.tile, RungsColors.tileDeep)))
                .border(2.dp, RungsColors.gold, RoundedCornerShape(28.dp))
                .clearAndSetSemantics { testTag = "peek" },
            contentAlignment = Alignment.Center,
        ) {
            Text(last, fontSize = size, lineHeight = size)
        }
    }
}
