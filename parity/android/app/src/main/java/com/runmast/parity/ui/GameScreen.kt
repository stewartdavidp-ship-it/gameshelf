package com.runmast.parity.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.animateIntOffsetAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.runmast.parity.engine.Game
import com.runmast.parity.engine.Kind
import com.runmast.parity.engine.Level
import com.runmast.parity.engine.Lessons
import com.runmast.parity.engine.Parity
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/** Debug builds only: a control broken on purpose, so the tap test can prove it catches one (parityBreak=menu). */
object DebugSwitches { var broken: String? = null }

/** The game screen (mock-up 1): header, the big "moves from home" number, the board, the message line, your path, the dock. */
@Composable
fun GameScreen(model: GameModel, onMenu: () -> Unit) {
    ParityBackground(Modifier.testTag("game")) {
        BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding(), contentAlignment = Alignment.TopCenter) {
            val layout = GameLayout(maxWidth, maxHeight)
            // Turning swaps the two layouts: a tile under a finger, or a held "Show me", is let go.
            LaunchedEffect(layout.sideBySide) { model.letGo() }
            val g = model.game
            if (g != null && layout.sideBySide) {
                // Sideways on a tablet: the board on the left, everything else in a panel on the right.
                Column(Modifier.width(layout.columnWidth).fillMaxHeight().padding(bottom = 8.dp)) {
                    Header(model, layout, onMenu)
                    Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(GameLayout.GUTTER), verticalAlignment = Alignment.CenterVertically) {
                        SizedBoard(model, g, layout, Modifier.width(layout.board).fillMaxHeight())
                        Column(Modifier.width(layout.panel), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                            Goal(model, g, layout); MessageLine(model, layout); Controls(model, g, layout)
                        }
                    }
                }
                return@BoxWithConstraints
            }
            // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
            Column((if (layout.wide) Modifier.width(layout.columnWidth) else Modifier.fillMaxWidth().padding(horizontal = 16.dp))
                .fillMaxHeight().padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(if (layout.wide) 16.dp else 12.dp)) {
                Header(model, layout, onMenu)
                if (g == null) {
                    Spacer(Modifier.weight(1f))
                    CircularProgressIndicator(color = PColors.ok, modifier = Modifier.align(Alignment.CenterHorizontally))
                    Text(model.message.text, style = label(13.sp), color = PColors.muted, modifier = Modifier.align(Alignment.CenterHorizontally))
                    Spacer(Modifier.weight(1f))
                    return@Column
                }
                Goal(model, g, layout)
                if (layout.wide) SizedBoard(model, g, layout, Modifier.weight(1f).fillMaxWidth())
                else Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) { Board(model, g, layout) }
                MessageLine(model, layout)
                Controls(model, g, layout)
            }
        }
    }
}

/** The board at its tablet size, in the middle of the room it is given, smaller if the room is. */
@Composable
private fun SizedBoard(model: GameModel, g: Game, layout: GameLayout, modifier: Modifier) {
    BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
        Box(Modifier.size(minOf(maxWidth, maxHeight, layout.board))) { Board(model, g, layout) }
    }
}

/** What to reach: today's button (on practice and free boards) and the number, or the lesson. */
@Composable
private fun Goal(model: GameModel, g: Game, layout: GameLayout) {
    if (!g.kind.isDaily && !g.kind.isLesson) TodayButton(model)
    val l = model.lesson
    if (l != null) LessonHeader(l, (g.kind as Kind.Lesson).n, layout) else Hero(g, layout)
}

@Composable
private fun MessageLine(model: GameModel, layout: GameLayout) {
    Text(model.message.text, style = label((12.5f * layout.textScale).sp), textAlign = TextAlign.Center,
        color = when (model.message.tone) { GameModel.Message.Tone.good -> PColors.ok; GameModel.Message.Tone.warn -> PColors.accent; else -> PColors.muted },
        modifier = Modifier.fillMaxWidth().heightIn(min = 36.dp * layout.textScale).testTag("message"))
}

@Composable
private fun Controls(model: GameModel, g: Game, layout: GameLayout) {
    when {
        model.inLesson -> BigButton("Show me where", Modifier.testTag("hint")) { model.hint() }
        g.over -> BigRow {
            BigButton("Result", Modifier.weight(1f).testTag("see-results"), primary = true) { model.showFinish = true }
            BigButton("New board", Modifier.weight(1f).testTag("next-board")) { model.nextBoard() }
        }
        else -> { PathPanel(model, g, layout.wide); Dock(model) }
    }
}

@Composable
private fun Header(model: GameModel, layout: GameLayout, onMenu: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Parity", style = numeral((28 * layout.textScale).sp), color = PColors.ink)
        val g = model.game
        if (g != null && !g.kind.isLesson) {
            Text(chip(model, g), style = label((11 * layout.textScale).sp), letterSpacing = 1.2.sp, color = PColors.accent, maxLines = 1,
                modifier = Modifier.border(1.dp, PColors.accent, RoundedCornerShape(6.dp)).padding(horizontal = 7.dp, vertical = 3.dp).testTag("chip"))
        }
        Spacer(Modifier.weight(1f))
        if (model.inLesson) {
            TextButton(onClick = { model.skipLessons() }, modifier = Modifier.testTag("lesson-skip")) {
                Text("Skip", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = PColors.muted)
            }
        } else {
            Box(Modifier.size(42.dp).panel(12.dp).clickable { if (DebugSwitches.broken != "menu") onMenu() }
                .semantics { contentDescription = "Menu"; role = Role.Button }.testTag("menu"), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Menu, contentDescription = null, tint = PColors.ink)
            }
        }
    }
}

private fun chip(model: GameModel, g: Game): String = when (val k = g.kind) {
    is Kind.Starter -> {
        val s = model.store.stats.starterStep
        if (s >= Level.starterLadder.size) "PRACTICE" else "PRACTICE · ${minOf(s + 1, Level.starterLadder.size)} OF ${Level.starterLadder.size}"
    }
    is Kind.Daily -> "TODAY #${com.runmast.parity.engine.Daily.number(k.day)} · ${g.rules.label.uppercase()}"
    Kind.Free -> "PRACTICE · ${g.rules.label.uppercase()} · FREE"
    is Kind.Lesson -> ""
}

/** On practice and free boards: the way to today's puzzle, big enough that nobody wonders which board they're on. */
@Composable
private fun TodayButton(model: GameModel) {
    val t = model.todayInfo
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
        .background(if (t.done) PColors.ok.copy(alpha = 0.14f) else PColors.accent)
        .border(1.dp, if (t.done) PColors.ok else Color.Transparent, RoundedCornerShape(12.dp))
        .clickable { model.playToday() }
        .semantics(mergeDescendants = true) {
            role = Role.Button
            contentDescription = if (t.done) "Today’s puzzle, number ${t.number}: done. See your result" else "Play today’s puzzle, number ${t.number}, ${t.rules.label}, par ${t.par}"
        }
        .testTag("play-today").padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val c = if (t.done) PColors.ok else PColors.bgDeep
        Text(if (t.done) "✓" else "📅", fontSize = 15.sp, color = c)
        Text(if (t.done) "Today’s puzzle: done" else "Play today’s puzzle", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = c, maxLines = 1)
        Text("#${t.number} · par ${t.par}", fontSize = 13.sp, color = c.copy(alpha = 0.8f), maxLines = 1)
        Spacer(Modifier.weight(1f))
        Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = c, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun Hero(g: Game, layout: GameLayout) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (g.over) "0" else "${g.distance}", style = numeral((62 * layout.textScale).sp), color = if (g.over) PColors.ok else PColors.ink,
                modifier = Modifier.semantics { contentDescription = "${g.distance} moves from home" }.testTag("distance"))
            Column(Modifier.padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(if (g.over) (if (g.shown) "home, shown" else "home!") else "moves from home", fontSize = (15 * layout.textScale).sp, color = PColors.muted)
                Text(buildAnnotatedString {
                    withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append("${g.moves}") }; append(" made · par ")
                    withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append("${g.par}") }; append(" · best yet ")
                    withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append("${g.best}") }
                    if (g.adrift > 0) append(" · ${g.adrift} adrift")
                }, fontSize = (14 * layout.textScale).sp, color = PColors.ink.copy(alpha = 0.85f))
            }
        }
        val f = if (g.par == 0) 1f else (g.par - g.distance).coerceAtLeast(0).toFloat() / g.par
        val shown by animateFloatAsState(f, spring(stiffness = Spring.StiffnessLow), label = "meter")
        BoxWithConstraints(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(PColors.track)) {
            Box(Modifier.fillMaxHeight().width(maxOf(8.dp, maxWidth * shown)).clip(CircleShape)
                .background(Brush.horizontalGradient(listOf(Color(0xFF2F6F8F), PColors.ok))))
        }
    }
}

@Composable
private fun LessonHeader(l: Lessons.Lesson, n: Int, layout: GameLayout) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Lessons.all.indices.forEach { i ->
                Box(Modifier.height(8.dp).width(if (i == n) 22.dp else 8.dp).clip(CircleShape).background(if (i == n) PColors.ink else PColors.line))
            }
        }
        Text(l.title, style = numeral((28 * layout.textScale).sp), color = PColors.ink, modifier = Modifier.testTag("lesson-title"))
        Text(l.text, fontSize = (16 * layout.textScale).sp, color = PColors.muted)
    }
}

// The board

/** The 3 × 3 board. Drag a tile to where it can go (the squares it can take light up), or tap it and then tap one. */
@Composable
private fun Board(model: GameModel, g: Game, layout: GameLayout) {
    BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio(1f, matchHeightConstraintsFirst = true)) {
        val side = minOf(maxWidth, maxHeight)
        val pad = layout.tileGap; val gap = layout.tileGap; val corner = RoundedCornerShape(layout.boardCorner)
        val cell = (side - pad * 2 - gap * 2) / 3
        val density = LocalDensity.current
        val cellPx = with(density) { cell.toPx() }; val padPx = with(density) { pad.toPx() }; val gapPx = with(density) { gap.toPx() }
        fun origin(sq: Int) = IntOffset((padPx + (sq % 3) * (cellPx + gapPx)).roundToInt(), (padPx + (sq / 3) * (cellPx + gapPx)).roundToInt())
        fun squareAt(p: Offset): Int? {
            val c = Math.floorDiv((p.x - padPx + gapPx / 2).toInt(), (cellPx + gapPx).toInt())
            val r = Math.floorDiv((p.y - padPx + gapPx / 2).toInt(), (cellPx + gapPx).toInt())
            return if (c in 0..2 && r in 0..2) r * 3 + c else null
        }
        Box(Modifier.size(side).clip(corner).background(PColors.boardBg).border(1.dp, PColors.line, corner)
            .semantics { contentDescription = "Board" }.testTag("board")) {
            for (sq in 0 until 9) Box(Modifier.offset { origin(sq) }.size(cell).clip(RoundedCornerShape(cell * 0.2f)).background(Color.Black.copy(alpha = 0.22f)))
            val active = model.dragging ?: model.selected
            val targets = active?.let(model::targets) ?: emptyList()
            for (v in 1..9) {
                val sq = g.board.indexOf(v)
                key(v) {
                    val lifted = model.dragging == sq
                    var drag by remember { mutableStateOf(Offset.Zero) }
                    val at by animateIntOffsetAsState(origin(sq), spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMediumLow), label = "tile$v")
                    val square by rememberUpdatedState(sq)
                    val canGo = model.targets(sq)
                    Box(Modifier.offset { if (lifted) IntOffset(at.x + drag.x.roundToInt(), at.y + drag.y.roundToInt()) else at }
                        .zIndex(if (lifted) 10f else if (model.selected == sq) 5f else 0f)
                        .pointerInput(v, cellPx) {
                            detectDragGestures(
                                onDragStart = { drag = Offset.Zero; model.dragChanged(square, square) },
                                onDrag = { change, amount ->
                                    change.consume(); drag += amount
                                    val o = origin(square)
                                    model.dragChanged(square, squareAt(Offset(o.x + cellPx / 2 + drag.x, o.y + cellPx / 2 + drag.y)))
                                },
                                onDragEnd = {
                                    val o = origin(square)
                                    val to = squareAt(Offset(o.x + cellPx / 2 + drag.x, o.y + cellPx / 2 + drag.y))
                                    drag = Offset.Zero; model.dragEnded(square, to)
                                },
                                onDragCancel = { drag = Offset.Zero; model.dragEnded(square, null) },
                            )
                        }
                        .clickable { model.tap(square) }
                        .semantics {
                            contentDescription = "$v, ${if (v % 2 == 1) "odd" else "even"}, row ${sq / 3 + 1} column ${sq % 3 + 1}" +
                                (if (Parity.goal[sq] == v) ", home" else "") +
                                (if (sq in model.hintSquares) ", hint" else if (sq in targets) ", can go here" else "")
                            selected = model.selected == sq
                            customActions = canGo.map { t -> CustomAccessibilityAction("Swap with ${g.board[t]}") { model.tap(sq); model.tap(t); true } }
                        }
                        .testTag("tile-$v")) {
                        Tile(v, cell, home = Parity.goal[sq] == v, lifted = lifted, picked = model.selected == sq, target = sq in targets,
                            hover = model.hover == sq, hint = sq in model.hintSquares, lit = g.over && model.cascade >= v, cursor = model.cursor == sq)
                    }
                }
            }
        }
    }
}

/** One tile: a weighted piece with a base under it, its pair's color, and grooves that show which way it moves. */
@Composable
private fun Tile(value: Int, size: Dp, home: Boolean, lifted: Boolean, picked: Boolean, target: Boolean, hover: Boolean, hint: Boolean, lit: Boolean, cursor: Boolean) {
    val color = PColors.pair(value)
    val r = size * 0.2f
    val k = if (size > 130.dp) size / 110.dp else 1f   // a tablet's tile: its fine lines grow with it
    val shape = RoundedCornerShape(r)
    val scale by animateFloatAsState(if (lifted) 1.1f else if (picked) 1.04f else 1f, spring(dampingRatio = 0.7f), label = "lift")
    val top by animateColorAsState(if (lit) PColors.okDeep else PColors.tileTop, label = "lit")
    var pulse by remember { mutableStateOf(false) }
    LaunchedEffect(hint) { pulse = false; if (hint) repeat(5) { pulse = !pulse; delay(450) }; pulse = false }
    val ring by animateFloatAsState(if (hint && pulse) 1.06f else 1f, label = "pulse")
    Box(Modifier.size(size).scale(scale).rotate(if (lifted) -3f else 0f)) {
        Box(Modifier.matchParentSize().offset(y = if (lifted) 9.dp else 5.dp).clip(shape).background(PColors.tileBase))
        Box(Modifier.matchParentSize().shadow(if (lifted) 16.dp else 4.dp, shape).clip(shape)
            .background(Brush.linearGradient(listOf(top, PColors.tileBottom)))
            .border(1.dp, PColors.tileEdge, shape)
            .drawBehind {
                val inset = this.size.width * 0.14f
                val w = this.size.width - inset * 2; val h = this.size.height - inset * 2
                for (i in 0 until 5) {
                    val f = (i + 0.5f) / 5
                    if (value % 2 == 1) drawLine(color.copy(alpha = 0.2f), Offset(inset, inset + h * f), Offset(inset + w, inset + h * f), 2.dp.toPx() * k)
                    else drawLine(color.copy(alpha = 0.2f), Offset(inset + w * f, inset), Offset(inset + w * f, inset + h), 2.dp.toPx() * k)
                }
                val bw = this.size.width * 0.62f
                drawRoundRect(color.copy(alpha = 0.9f), Offset((this.size.width - bw) / 2, this.size.height * 0.92f - 4.dp.toPx() * k),
                    Size(bw, 4.dp.toPx() * k), CornerRadius(2.dp.toPx() * k))
                if (home) {
                    val c = Offset(this.size.width * 0.9f - 4.5.dp.toPx() * k, this.size.height * 0.1f + 4.5.dp.toPx() * k)
                    drawCircle(PColors.ok.copy(alpha = 0.35f), 8.dp.toPx() * k, c)
                    drawCircle(PColors.ok, 4.5.dp.toPx() * k, c)
                }
            }, contentAlignment = Alignment.Center) {
            Text("$value", style = numeral((size.value * 0.52f).sp), color = if (lit) PColors.ink else color)
        }
        if (target || picked || hint) {
            val c = if (hint) PColors.accent else if (picked) color else PColors.ok
            Box(Modifier.matchParentSize().scale(ring).clip(shape).background(c.copy(alpha = if (hover) 0.22f else 0.08f))
                .border((if (hover) 5.dp else 3.dp) * k, c, shape))
        }
        // Where the arrow keys are: a white ring just inside the tile, so it reads on a picked or lit one too.
        if (cursor) Box(Modifier.matchParentSize().padding(5.dp * k).border(3.dp * k, PColors.ink, RoundedCornerShape(r * 0.8f)))
    }
}

// Your path

/** Your path home: drag along it to go back (undo) and forward again (redo); the dot marks your best. */
@Composable
private fun PathPanel(model: GameModel, g: Game, wide: Boolean) {
    val small = if (wide) 14.5.sp else 12.sp
    Column(Modifier.fillMaxWidth().panel().padding(horizontal = 10.dp, vertical = 6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Your path · drag back to undo", fontSize = small, color = PColors.muted, modifier = Modifier.weight(1f))
            Text("◎ Best", fontSize = small, fontWeight = FontWeight.SemiBold, color = PColors.ok,
                modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { model.backToBest() }.padding(horizontal = 8.dp, vertical = 6.dp).testTag("path-best"))
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Box(Modifier.size(40.dp, 44.dp).clip(RoundedCornerShape(10.dp)).clickable { model.undo() }.semantics { contentDescription = "Undo"; role = Role.Button }
                .testTag("undo"), contentAlignment = Alignment.Center) { Icon(Icons.AutoMirrored.Filled.ArrowBack, null, tint = PColors.ink) }
            var width by remember { mutableIntStateOf(1) }
            val game by rememberUpdatedState(g)
            fun scrub(x: Float) {
                val span = pathSpan(game.dists, game.par)
                model.stepTo((x / maxOf(width, 1) * span).roundToInt().coerceIn(0, game.lineLength))
            }
            PathChart(g.dists, g.moves, g.par, Modifier.weight(1f).height(if (wide) 80.dp else 54.dp)
                .pointerInput(Unit) { width = size.width; detectTapGestures { scrub(it.x) } }
                .pointerInput(Unit) { detectHorizontalDragGestures { change, _ -> change.consume(); scrub(change.position.x) } }
                .semantics {
                    contentDescription = "Your path"
                    stateDescription = "Move ${g.moves} of ${g.lineLength}, ${g.distance} from home"
                }.testTag("path"))
            Box(Modifier.size(40.dp, 44.dp).clip(RoundedCornerShape(10.dp)).clickable { model.redo() }.semantics { contentDescription = "Redo"; role = Role.Button }
                .testTag("redo"), contentAlignment = Alignment.Center) { Icon(Icons.AutoMirrored.Filled.ArrowForward, null, tint = PColors.ink) }
        }
    }
}

fun pathSpan(dists: List<Int>, par: Int) = maxOf(par, dists.size - 1, 1)

/** The chart itself, used on the board, the finish sheet and (redrawn) the share picture. */
@Composable
fun PathChart(dists: List<Int>, cursor: Int, par: Int, modifier: Modifier, color: Color = PColors.ok, lineWidth: Dp = 3.dp, showCursor: Boolean = true) {
    Canvas(modifier) {
        val span = pathSpan(dists, par).toFloat()
        val top = maxOf(dists.maxOrNull() ?: par, par, 1).toFloat()
        val p4 = 4.dp.toPx()
        fun pt(i: Int, d: Int) = Offset(p4 + i / span * (this.size.width - 2 * p4), p4 + (1 - d / top) * (this.size.height - 2 * p4))
        drawLine(PColors.parLine, pt(0, par), pt(par, 0), 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
        fun line(from: Int, to: Int) = androidx.compose.ui.graphics.Path().apply {
            for (i in from..to) { val p = pt(i, dists[i]); if (i == from) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
        }
        if (cursor < dists.size - 1) drawPath(line(cursor, dists.size - 1), color.copy(alpha = 0.3f), style = Stroke(lineWidth.toPx(), join = StrokeJoin.Round))
        drawPath(line(0, cursor), color, style = Stroke(lineWidth.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        val best = dists.indexOf(dists.minOrNull() ?: 0)
        if (best >= 0) drawCircle(color, 4.5.dp.toPx(), pt(best, dists[best]))
        if (showCursor) {
            val c = pt(cursor, dists[cursor])
            drawRoundRect(PColors.ink, Offset(c.x - 3.dp.toPx(), 0f), Size(6.dp.toPx(), this.size.height), CornerRadius(3.dp.toPx()))
        }
    }
}

// The dock

@Composable
private fun Dock(model: GameModel) {
    BigRow {
        BigButton("💡 Hint", Modifier.weight(1f).testTag("hint")) { model.hint() }
        ShowMe(model, Modifier.weight(1f))
    }
}

/** Hold to play the answer; the longer you hold, the faster it plays. Let go to stop. A short tap only explains. */
@Composable
private fun ShowMe(model: GameModel, modifier: Modifier) {
    var holding by remember { mutableStateOf(false) }
    val playing = model.playing
    val scale by animateFloatAsState(if (holding) 0.97f else 1f, label = "hold")
    Row(modifier.heightIn(min = 54.dp).scale(scale).clip(RoundedCornerShape(16.dp))
        .background(if (playing) PColors.accent.copy(alpha = 0.18f) else PColors.panel)
        .border(1.dp, if (playing) PColors.accent else PColors.line, RoundedCornerShape(16.dp))
        .pointerInput(Unit) {
            coroutineScope {
                detectTapGestures(onPress = {
                    holding = true
                    var started = false
                    val job: Job = launch { delay(500); started = true; model.startPlayback() }
                    tryAwaitRelease()
                    holding = false
                    job.cancel()
                    if (started) model.stopPlayback() else model.tapShowMe()
                })
            }
        }
        .semantics(mergeDescendants = true) {
            role = Role.Button
            contentDescription = "Show me. Hold to play the answer. It ends the board as shown, not solved."
            onClick { model.tapShowMe(); true }
            customActions = listOf(CustomAccessibilityAction("Play the whole answer") { model.startPlayback(); true })
        }
        .testTag("show-me"), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Text(if (playing) "■ Playing…" else "▶ Show me", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = if (playing) PColors.accent else PColors.ink)
        Text("  hold", fontSize = 12.sp, color = PColors.muted)
    }
}
