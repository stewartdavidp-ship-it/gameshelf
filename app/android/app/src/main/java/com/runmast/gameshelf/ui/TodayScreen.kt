package com.runmast.gameshelf.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.gameshelf.data.ShelfGame
import com.runmast.gameshelf.data.ShelfResult
import java.time.format.DateTimeFormatter
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayScreen(model: HubModel, nav: HubNav, scroll: androidx.compose.foundation.ScrollState, onGame: (String) -> Unit, onShare: () -> Unit,
                onPaste: () -> Unit, onReminder: (Boolean) -> Unit, goDiscover: () -> Unit) {
    PullToRefreshBox(model.refreshing, onRefresh = { model.refresh() }, Modifier.fillMaxSize().testTag("today")) {
        Column(Modifier.fillMaxSize().verticalScroll(scroll).reading(LocalLayout.current.listMax).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Header(model)
            Shelf(model, onGame, Modifier.padding(top = 6.dp, bottom = 12.dp))
            if (model.askReminder) ReminderAsk(onReminder)
            if (model.history.results.isEmpty()) Welcome()
            for (g in model.shelfGames) KeyRow(nav, HubPage.Game(g.id)) { GameCard(model, g, onGame) }
            if (model.shelf.isEmpty()) Column(Modifier.fillMaxWidth().card(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Your shelf is empty", fontWeight = FontWeight.Bold, fontSize = 17.sp)
                VioletButton("Find games in Discover", goDiscover, tag = "empty-discover")
            }
            Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                VioletButton("Share my day", onShare, Modifier.weight(1f).height(48.dp), enabled = model.history.on(model.today).isNotEmpty(), tag = "share-day")
                QuietButton("Paste", onPaste, Modifier.weight(1f).height(48.dp), tag = "paste")
            }
            Text("Results from Slate, Parity, Rungs, Quotle and Word Boxing on this ${deviceName()} appear here by themselves. For other games, " +
                "share the result to Game Shelf, or copy it and tap Paste.", fontSize = 13.sp, color = Palette.muted)
        }
    }
}

@Composable
private fun Header(model: HubModel) {
    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(model.today.date.format(DateTimeFormatter.ofPattern("EEEE, MMMM d", Locale.US)).uppercase(),
                fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.muted)
            BigTitle("Today")
            val left = model.leftToday.size
            val parts = buildList {
                if (model.shelfStreak > 0) add("🔥 ${model.shelfStreak}-day shelf streak")
                add(when { model.shelf.isEmpty() -> "No games on your shelf"; left == 0 -> "Shelf done for today"; else -> "$left left to play" })
            }
            Text(parts.joinToString(" · "), Modifier.testTag("streak-line"), fontSize = 14.sp, color = Palette.muted)
        }
        GoalRing(model.shelfPlayedToday.size, model.goalCount)
    }
}

/** How many of today's games are done, against the goal. */
@Composable
fun GoalRing(done: Int, goal: Int) {
    val f by animateFloatAsState(if (goal == 0) 0f else minOf(1f, done.toFloat() / goal), spring(), label = "ring")
    Box(Modifier.size(62.dp).testTag("goal-ring").clearAndSetSemantics { contentDescription = "$done of $goal played today" },
        contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(4.dp)) {
            val w = 7.dp.toPx()
            drawArc(Palette.line, 0f, 360f, false, style = Stroke(w))
            drawArc(if (f >= 1f) Palette.good else Palette.lavender, -90f, 360f * f, false, style = Stroke(w, cap = StrokeCap.Round))
        }
        Text("$done/$goal", fontSize = 16.sp, fontWeight = FontWeight.Black)
    }
}

/**
 * Today's games as books on a shelf. A spine is lit, with a check, once that game has a result today; a result that just
 * arrived from its app makes the spine hop as it lights. Tap a spine for that game.
 */
@Composable
fun Shelf(model: HubModel, onGame: (String) -> Unit, modifier: Modifier = Modifier) {
    val games = model.shelfGames
    Box(modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).semantics { contentDescription = "Your shelf" }) {
        Box(Modifier.padding(bottom = 10.dp)) {
            Row(Modifier.padding(horizontal = 10.dp).padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(5.dp),
                verticalAlignment = Alignment.Bottom) {
                games.forEachIndexed { i, g ->
                    Spine(g, g.id in model.playedToday, g.id in model.justArrived, i,
                        Modifier.testTag("spine-${g.id}").clickable { onGame(g.id) })
                }
            }
            Plank(Modifier.matchParentSize().wrapContentHeight(Alignment.Bottom).offset(y = 9.dp))
        }
    }
}

private val heights = listOf(104, 96, 110, 100, 92, 88, 106, 98)

@Composable
fun Spine(game: ShelfGame, played: Boolean, arrived: Boolean, index: Int, modifier: Modifier = Modifier) {
    val height = heights[game.id.sumOf { it.code } % heights.size].dp
    val width = if (game.isOriginal) 44.dp else 36.dp
    var hop by remember { mutableStateOf(false) }
    val lift by animateDpAsState(if (hop) (-12).dp else 0.dp, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMedium), label = "hop")
    LaunchedEffect(arrived) {
        if (arrived) { kotlinx.coroutines.delay(300L + index * 50L); hop = true; kotlinx.coroutines.delay(250); hop = false }
    }
    val dim by animateFloatAsState(if (played) 1f else 0f, tween(400), label = "lit")
    Box(modifier.offset(y = lift).clearAndSetSemantics { contentDescription = "${game.name}, ${if (played) "played today" else "not played yet"}" }) {
        val c = lerpColor(Palette.ink, game.color, 0.55f + 0.45f * dim).let { desaturate(it, 0.25f + 0.75f * dim) }
        Column(Modifier.size(width, height)
            .background(Brush.horizontalGradient(listOf(c, c.copy(alpha = 0.75f).compositeOver(Palette.ink))),
                RoundedCornerShape(topStart = 5.dp, topEnd = 5.dp, bottomStart = 2.dp, bottomEnd = 2.dp))
            .padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(game.icon, fontSize = (width.value * 0.38f).sp)
            Box(Modifier.weight(1f).padding(vertical = 4.dp), contentAlignment = Alignment.Center) {
                Text(game.name.uppercase(), Modifier.vertical().rotate(-90f), fontSize = 8.sp, fontWeight = FontWeight.Black,
                    letterSpacing = 1.sp, maxLines = 1, softWrap = false, color = Color.White.copy(alpha = 0.6f + 0.4f * dim))
            }
        }
        if (played) Box(Modifier.align(Alignment.TopEnd).offset(x = 7.dp, y = (-8).dp).size(18.dp).background(Palette.good, CircleShape),
            contentAlignment = Alignment.Center) { Text("✓", fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.Black) }
    }
}

/** Turns a child on its side: its width becomes the height. Use with rotate(±90). */
fun Modifier.vertical() = layout { m, _ ->
    val p = m.measure(Constraints())
    layout(p.height, p.width) { p.place(-(p.width - p.height) / 2, (p.width - p.height) / 2) }
}

private fun lerpColor(a: Color, b: Color, t: Float) = Color(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t)
private fun desaturate(c: Color, sat: Float): Color {
    val l = 0.3f * c.red + 0.59f * c.green + 0.11f * c.blue
    return Color(l + (c.red - l) * sat, l + (c.green - l) * sat, l + (c.blue - l) * sat)
}
private fun Color.compositeOver(bg: Color) = Color(red * alpha + bg.red * (1 - alpha), green * alpha + bg.green * (1 - alpha), blue * alpha + bg.blue * (1 - alpha))

/** The plank the books stand on. */
@Composable
fun Plank(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(10.dp).shadow(7.dp, RoundedCornerShape(3.dp))
        .background(Brush.verticalGradient(listOf(Palette.plankTop, Palette.plankBottom)), RoundedCornerShape(3.dp)))
}

@Composable
private fun ReminderAsk(onAnswer: (Boolean) -> Unit) {
    Column(Modifier.fillMaxWidth().card().testTag("reminder-ask"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Remind you in the evening?", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        Text("At 7:30 PM, only on days something on your shelf is still unplayed. Change the time in More.", fontSize = 14.sp, color = Palette.muted)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            VioletButton("Yes, remind me", { onAnswer(true) }, tag = "reminder-yes")
            QuietButton("Not now", { onAnswer(false) }, tag = "reminder-no")
        }
    }
}

@Composable
private fun Welcome() {
    Column(Modifier.fillMaxWidth().card().testTag("welcome"), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("Welcome to Game Shelf", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        Text("Play Slate, Parity, Rungs, Quotle or Word Boxing on this ${deviceName()} and the result lands here on its own: no copying, " +
            "no pasting. Every other daily game you log by sharing or pasting its result.", fontSize = 14.sp, color = Palette.muted)
    }
}

/** One game on Today: its result, or Play. */
@Composable
fun GameCard(model: HubModel, game: ShelfGame, onGame: (String) -> Unit) {
    val results = model.todayResults(game.id)
    val arrived = game.id in model.justArrived
    val chosen = LocalChosen.current == HubPage.Game(game.id)
    Column(Modifier.fillMaxWidth()
        .then(if (arrived) Modifier.border(2.dp, Palette.good, RoundedCornerShape(16.dp)) else Modifier.chosen(chosen))
        .card(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.weight(1f).testTag("card-${game.id}").semantics { selected = chosen }.clickable { onGame(game.id) },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                GameIcon(game)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(results.firstOrNull()?.puzzleNumber?.let { "${game.name} #$it" } ?: game.name, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        results.firstOrNull()?.let { SourceTag(it.source) }
                    }
                    if (results.isEmpty()) Text("Not played yet", fontSize = 14.sp, color = Palette.muted)
                    for (r in results) Text(buildAnnotatedString {
                        withStyle(SpanStyle(color = if (r.won) Palette.good else Palette.bad, fontWeight = FontWeight.Bold)) { append(if (r.won) "Solved" else "Not solved") }
                        withStyle(SpanStyle(color = Palette.muted)) { append(" · " + detail(r)) }
                    }, fontSize = 14.sp)
                }
                if (results.isNotEmpty()) Text("›", fontSize = 22.sp, color = Palette.muted)
            }
            if (results.isEmpty()) VioletButton("Play", { model.open(game.id) }, tag = "play-${game.id}")
        }
        results.firstOrNull()?.shortGrid?.let { Text(it, Modifier.padding(start = 52.dp), fontSize = 13.sp, lineHeight = 15.sp) }
    }
}

private fun detail(r: ShelfResult): String {
    var s = r.summary
    r.mode?.takeIf { it.endsWith(" daily") }?.let { m -> s = m.removeSuffix(" daily").replaceFirstChar(Char::uppercase) + " · " + s }
    if (r.perfect && r.won) s += " ⭐"
    return s
}
