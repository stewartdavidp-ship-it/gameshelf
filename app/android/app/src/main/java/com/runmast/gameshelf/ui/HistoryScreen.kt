package com.runmast.gameshelf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.gameshelf.data.DayKey
import com.runmast.gameshelf.data.ShelfGame
import java.time.DayOfWeek
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HistoryScreen(model: HubModel, nav: HubNav, scroll: androidx.compose.foundation.ScrollState, onGame: (String) -> Unit, onDay: (DayKey) -> Unit) {
    var month by rememberSaveable { mutableStateOf(model.today.toString().take(7)) }
    val chosen = LocalChosen.current
    val markedDay = (chosen as? HubPage.Day)?.day
    // The arrow keys can walk into another month.
    LaunchedEffect(markedDay) { markedDay?.let { month = it.toString().take(7) } }
    PullToRefreshBox(model.refreshing, onRefresh = { model.refresh() }, Modifier.fillMaxSize().testTag("history")) {
        Column(Modifier.fillMaxSize().verticalScroll(scroll).reading(LocalLayout.current.listMax).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            BigTitle("History", Modifier.padding(top = 8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                StatTile("🔥 ${model.shelfStreak}", "shelf streak", Modifier.weight(1f))
                StatTile("${model.history.bestShelfStreak()}", "best streak", Modifier.weight(1f))
                StatTile("${model.history.results.size}", "games played", Modifier.weight(1f))
            }
            KeyRow(nav, markedDay?.let { HubPage.Day(it) }) { MonthCalendar(model, YearMonth.parse(month), markedDay, { month = it.toString() }, onDay) }
            Text("Darker means more of your shelf played that day. Tap a day for its results.", fontSize = 13.sp, color = Palette.muted)
            Text("Your games", Modifier.padding(top = 6.dp), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Column {
                for (g in historyGames(model).map(model::game)) {
                    val on = chosen == HubPage.Game(g.id)
                    KeyRow(nav, HubPage.Game(g.id)) {
                        GameRow(model, g, Modifier.background(if (on) Palette.raised else Color.Transparent, RoundedCornerShape(12.dp))
                            .testTag("history-${g.id}").semantics { selected = on }.clickable { onGame(g.id) }.padding(horizontal = if (LocalLayout.current.wide) 8.dp else 0.dp))
                    }
                    HorizontalDivider(color = Palette.line)
                }
            }
        }
    }
}

/** The shelf, then any game with results that isn't on it. */
fun historyGames(model: HubModel): List<String> =
    model.shelf + model.history.results.map { it.gameId }.toSet().minus(model.shelf.toSet()).sorted()

/** The latest day with a result, for the right pane before anything is chosen. */
fun lastPlayed(model: HubModel): DayKey = model.history.results.maxOfOrNull { it.day } ?: model.today

@Composable
fun GameRow(model: HubModel, game: ShelfGame, modifier: Modifier = Modifier) {
    val s = model.history.stats(game.id, model.today)
    Row(modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        GameIcon(game)
        Column(Modifier.weight(1f)) {
            Text(game.name, fontWeight = FontWeight.Bold, fontSize = 16.sp)
            Text(if (s.played == 0) "Not played yet" else "${s.played} played · ${s.winPercent}% · streak ${s.current} (best ${s.best})",
                fontSize = 13.sp, color = Palette.muted)
        }
        Text("›", fontSize = 22.sp, color = Palette.muted)
    }
}

/** A month, each day shaded by how much of the goal was played. */
@Composable
fun MonthCalendar(model: HubModel, month: YearMonth, marked: DayKey?, setMonth: (YearMonth) -> Unit, onDay: (DayKey) -> Unit) {
    val current = YearMonth.from(model.today.date)
    val firstDay = WeekFields.of(Locale.getDefault()).firstDayOfWeek
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(month.format(DateTimeFormatter.ofPattern("MMMM yyyy", Locale.US)), Modifier.weight(1f).testTag("month-title"),
                fontWeight = FontWeight.Bold, fontSize = 17.sp)
            TextButton({ model.haptics.select(); setMonth(month.minusMonths(1)) }, Modifier.testTag("month-prev")
                .semantics { contentDescription = "Previous month" }) { Text("‹", fontSize = 22.sp, color = Palette.lavender) }
            TextButton({ model.haptics.select(); setMonth(month.plusMonths(1)) }, Modifier.testTag("month-next")
                .semantics { contentDescription = "Next month" }, enabled = month < current) {
                Text("›", fontSize = 22.sp, color = if (month < current) Palette.lavender else Palette.line)
            }
        }
        val days = (1..month.lengthOfMonth()).map { DayKey(month.atDay(it)) }
        val blanks = (days.first().date.dayOfWeek.value - firstDay.value + 7) % 7
        val cells: List<DayKey?> = List(blanks) { null } + days
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (i in 0 until 7) Text(DayOfWeek.of((firstDay.value - 1 + i) % 7 + 1).getDisplayName(TextStyle.NARROW, Locale.US),
                Modifier.weight(1f), fontSize = 11.sp, color = Palette.muted, fontWeight = FontWeight.SemiBold,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
        for (week in cells.chunked(7)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (i in 0 until 7) {
                val d = week.getOrNull(i)
                if (d == null) Spacer(Modifier.weight(1f).height(38.dp)) else DayCell(model, d, d == marked, Modifier.weight(1f)) { onDay(d) }
            }
        }
    }
}

@Composable
private fun DayCell(model: HubModel, d: DayKey, marked: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val played = model.history.gamesPlayed(d).size
    val f = minOf(1f, played.toFloat() / maxOf(1, model.goalCount))
    val future = d > model.today
    val isToday = d == model.today
    val shape = RoundedCornerShape(9.dp)
    Box(modifier.height(38.dp)
        .background(if (f <= 0f) Palette.card else Palette.violet.copy(alpha = 0.25f + 0.75f * f), shape)
        .border(2.dp, if (marked) Palette.lavender else if (isToday) Palette.gold else Color.Transparent, shape)
        .clickable(enabled = !future, onClick = onClick)
        .testTag("day-$d")
        .semantics { selected = marked; contentDescription = "${d.date.format(DateTimeFormatter.ofPattern("MMMM d, yyyy", Locale.US))}: $played played" }
        .padding(start = 5.dp, top = 3.dp)) {
        Text("${d.day}", fontSize = 12.sp, fontWeight = if (isToday) FontWeight.Black else FontWeight.Medium,
            color = if (f > 0.5f) Color.White else if (future) Palette.line else Palette.muted)
    }
}

/** One day's results beside the calendar: a card for each game, in as many columns as fit. */
@Composable
fun DayPane(model: HubModel, day: DayKey, onShare: () -> Unit) {
    PaneColumn("day-view") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(day.date.format(DateTimeFormatter.ofPattern("EEEE, MMMM d, yyyy", Locale.US)), Modifier.weight(1f),
                fontWeight = FontWeight.Black, fontSize = 28.sp, lineHeight = 34.sp)
            QuietButton("Share", onShare, enabled = model.history.on(day).isNotEmpty(), tag = "day-share")
        }
        val rows = model.dayRows(day)
        if (rows.isEmpty()) Text("Nothing played on this day.", color = Palette.muted)
        InColumns(rows, LocalLayout.current.columns(260.dp), 12.dp, 12.dp) { (g, r) -> DayResult(g, r) }
    }
}

/** One result on a day: the game, how it went, its grid. */
@Composable
private fun DayResult(g: ShelfGame, r: com.runmast.gameshelf.data.ShelfResult) {
    Row(Modifier.fillMaxWidth().card(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        GameIcon(g, 34.dp)
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(g.name, fontWeight = FontWeight.Bold); SourceTag(r.source)
            }
            Text((if (r.won) "" else "✗ ") + r.summary + (r.mode?.let { " · $it" } ?: ""), fontSize = 14.sp,
                color = if (r.won) Palette.good else Palette.bad)
            r.shortGrid?.let { Text(it, fontSize = 12.sp, lineHeight = 14.sp) }
        }
    }
}

/** One day's results over the calendar, from a tap on a phone. */
@Composable
fun DaySheet(model: HubModel, day: DayKey, onShare: () -> Unit, onClose: () -> Unit) {
    HubSheet("day-view", onClose) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(day.date.format(DateTimeFormatter.ofPattern("EEEE, MMMM d, yyyy", Locale.US)), Modifier.weight(1f),
                    fontWeight = FontWeight.Bold, fontSize = 17.sp)
                TextButton(onShare, Modifier.testTag("day-share"), enabled = model.history.on(day).isNotEmpty()) { Text("Share") }
                TextButton(onClose, Modifier.testTag("day-done")) { Text("Done") }
            }
            val rows = model.dayRows(day)
            if (rows.isEmpty()) Text("Nothing played on this day.", color = Palette.muted)
            for ((g, r) in rows) DayResult(g, r)
        }
    }
}
