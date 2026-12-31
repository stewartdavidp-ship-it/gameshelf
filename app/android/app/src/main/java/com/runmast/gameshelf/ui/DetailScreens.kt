package com.runmast.gameshelf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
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
import com.runmast.gameshelf.data.GameStats
import com.runmast.gameshelf.data.Original
import com.runmast.gameshelf.data.ShelfResult
import java.time.format.DateTimeFormatter
import java.util.Locale

/** A page with a back arrow and a title. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Page(title: String, onBack: () -> Unit, tag: String, ownTitle: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    // Beside the list there's nothing to go back from: just the title, unless the page has its own.
    if (LocalLayout.current.twoPanes) return PaneColumn(tag) {
        if (!ownTitle) Text(title, fontSize = 28.sp, fontWeight = FontWeight.Black)
        content()
    }
    Column(Modifier.fillMaxSize().testTag(tag)) {
        TopAppBar(title = { Text(title, fontWeight = FontWeight.Bold) },
            navigationIcon = { TextButton(onBack, Modifier.testTag("back").semantics { contentDescription = "Back" }) { Text("‹ Back", color = Palette.lavender) } },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Palette.ink))
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).reading(LocalLayout.current.pageMax).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
    }
}

/** What's beside the list: a page at a reading width, scrolling on its own. */
@Composable
fun PaneColumn(tag: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().testTag(tag).verticalScroll(rememberScrollState()).reading(HubLayout.DETAIL_MAX).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
}

/** Items side by side in [columns] equal columns, row by row. */
@Composable
fun <T> InColumns(items: List<T>, columns: Int, across: androidx.compose.ui.unit.Dp, down: androidx.compose.ui.unit.Dp, item: @Composable (T) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(down)) {
        for (row in items.chunked(columns)) Row(horizontalArrangement = Arrangement.spacedBy(across)) {
            for (i in row) Box(Modifier.weight(1f)) { item(i) }
            repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

/** A row the arrow keys can reach: scrolls into view when a key chooses it. */
@Composable
fun KeyRow(nav: HubNav, page: HubPage?, content: @Composable () -> Unit) {
    val view = remember { BringIntoViewRequester() }
    val on = page != null && LocalChosen.current == page
    LaunchedEffect(nav.keyMoves) { if (on && nav.keyMoves > 0) view.bringIntoView() }
    Box(Modifier.bringIntoViewRequester(view)) { content() }
}

/** One game: its record, the spread of its results, every past day, and a way to open it. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun GameDetailScreen(model: HubModel, id: String, onBack: () -> Unit, onShareText: (String) -> Unit, onShelfChange: () -> Unit = {}) {
    val g = model.game(id)
    val s = model.history.stats(id, model.today)
    val results = model.history.forGame(id)
    var menuFor by remember { mutableStateOf<ShelfResult?>(null) }
    Page(g.name, onBack, "detail-$id", ownTitle = true) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            GameIcon(g, 56.dp)
            Column {
                Text(g.name, fontSize = 28.sp, fontWeight = FontWeight.Black)
                model.catalog.firstOrNull { it.id == id }?.let { c -> Text(c.description ?: c.facts, fontSize = 14.sp, color = Palette.muted) }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            StatTile("${s.played}", "played", Modifier.weight(1f))
            StatTile("${s.winPercent}%", "solved", Modifier.weight(1f))
            StatTile("${s.current}", "streak", Modifier.weight(1f))
            StatTile("${s.best}", "best", Modifier.weight(1f))
        }
        s.maxTries?.let { if (s.played > 0) TriesChart(s, it) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            VioletButton("Open ${g.name}", { model.open(id) }, Modifier.weight(1f).height(48.dp), tag = "detail-open")
            val on = model.onShelf(id)
            QuietButton(if (on) "On shelf ✓" else "Add to shelf", {
                onShelfChange()
                if (on) { model.remove(id); model.toast = "${g.name} is off your shelf." } else { model.add(id); model.toast = "${g.name} is on your shelf." }
            }, Modifier.weight(1f).height(48.dp), tag = "detail-shelf")
        }
        Text("Recent", Modifier.padding(top = 4.dp), fontWeight = FontWeight.Bold, fontSize = 17.sp)
        if (results.isEmpty()) Text(if (Original.find(id) != null) "Play ${g.name} on this ${deviceName()} and its results appear here by themselves."
            else "Share or paste ${g.name}'s result on Today to log it.", fontSize = 14.sp, color = Palette.muted)
        InColumns(results.take(60), LocalLayout.current.columns(240.dp), 24.dp, 0.dp) { r ->
            Column {
                Box {
                    Row(Modifier.fillMaxWidth().testTag("result-${r.day}-${r.mode ?: ""}")
                        .combinedClickable(onClick = { menuFor = r }, onLongClick = { menuFor = r }).padding(vertical = 9.dp)) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(r.day.date.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)) + (r.puzzleNumber?.let { " · #$it" } ?: "") +
                                (r.mode?.let { " · ${it.removeSuffix(" daily")}" } ?: ""), fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                            Text(r.summary, fontSize = 13.sp, color = Palette.muted)
                            r.shortGrid?.let { Text(it, fontSize = 12.sp, lineHeight = 14.sp) }
                        }
                        Text(if (r.won) "✓" else "✗", color = if (r.won) Palette.good else Palette.bad, fontWeight = FontWeight.Bold)
                    }
                    DropdownMenu(menuFor == r, { menuFor = null }) {
                        DropdownMenuItem({ Text("Share this result") }, { menuFor = null; onShareText(r.shareText ?: model.shareText(r.day)) },
                            Modifier.testTag("result-share"))
                        if (r.source == "paste") DropdownMenuItem({ Text("Delete this paste", color = Palette.bad) },
                            { menuFor = null; model.deletePasted(r) }, Modifier.testTag("result-delete"))
                    }
                }
                HorizontalDivider(color = Palette.line)
            }
        }
    }
}

@Composable
private fun TriesChart(s: GameStats, max: Int) {
    val top = maxOf(1, s.tries.values.maxOrNull() ?: 0, s.misses)
    val modal = s.tries.maxByOrNull { it.value }?.key
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Text("Tries to solve", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        for (n in 1..max) Bar("$n", s.tries[n] ?: 0, top, if (n == modal) Palette.violet else Palette.violet.copy(alpha = 0.5f))
        Bar("✗", s.misses, top, Palette.bad.copy(alpha = 0.6f))
    }
}

@Composable
private fun Bar(label: String, n: Int, top: Int, color: Color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, Modifier.width(14.dp), fontSize = 12.sp)
        BoxWithConstraints(Modifier.weight(1f).height(17.dp)) {
            Box(Modifier.width(maxOf(22.dp, maxWidth * (n.toFloat() / top))).fillMaxHeight().background(color, RoundedCornerShape(4.dp)),
                contentAlignment = Alignment.CenterEnd) { Text("$n", Modifier.padding(end = 5.dp), fontSize = 11.sp, fontWeight = FontWeight.Bold) }
        }
    }
}

/** Add, remove and reorder the shelf. */
@Composable
fun EditShelfScreen(model: HubModel, onBack: () -> Unit, goDiscover: () -> Unit) {
    // Beside the list on an upright tablet there's less room than on a phone: tighter buttons leave it to the names.
    val tight = LocalLayout.current.twoPanes
    val arrow = if (tight) Modifier.size(48.dp) else Modifier
    val inset = if (tight) PaddingValues(4.dp) else ButtonDefaults.TextButtonContentPadding
    Page("Your shelf", onBack, "edit-shelf") {
        Column {
            model.shelf.forEachIndexed { i, id ->
                val g = model.game(id)
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    GameIcon(g, 32.dp)
                    Text(g.name, Modifier.weight(1f))
                    TextButton({ model.move(id, -1) }, arrow.testTag("up-$id").semantics { contentDescription = "Move ${g.name} up" },
                        enabled = i > 0, contentPadding = inset) { Text("↑") }
                    TextButton({ model.move(id, 1) }, arrow.testTag("down-$id").semantics { contentDescription = "Move ${g.name} down" },
                        enabled = i < model.shelf.size - 1, contentPadding = inset) { Text("↓") }
                    TextButton({ model.remove(id) }, Modifier.testTag("remove-$id").semantics { contentDescription = "Take ${g.name} off" }, contentPadding = inset) {
                        Text("Remove", color = Palette.bad)
                    }
                }
                HorizontalDivider(color = Palette.line)
            }
        }
        Text("Taking a game off keeps its results in History.", fontSize = 13.sp, color = Palette.muted)
        VioletButton("Add games from Discover", goDiscover, tag = "shelf-add")
        for (o in Original.all.filter { !model.onShelf(it.id) }) QuietButton("Add ${o.name}", { model.add(o.id) }, tag = "shelf-add-${o.id}")
    }
}

@Composable
fun AboutScreen(model: HubModel, version: String, build: String, onBack: () -> Unit) {
    Page("About Game Shelf", onBack, "about") {
        Column(Modifier.fillMaxWidth().card(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((k, v) in listOf("Version" to version, "Build" to build, "Made by" to "runMast")) Row {
                Text(k, Modifier.weight(1f)); Text(v, Modifier.testTag("about-${k.lowercase()}"), color = Palette.muted)
            }
        }
        Text("When you report a problem, please include the version and build.", fontSize = 13.sp, color = Palette.muted)
        QuietButton("Game Shelf on the web", { model.openLink("https://gameshelf.co/app/") }, Modifier.fillMaxWidth(), tag = "link-web")
        QuietButton("Privacy", { model.openLink("https://gameshelf.co/privacy/") }, Modifier.fillMaxWidth(), tag = "link-privacy")
        Text("Game Shelf keeps everything on this ${deviceName()}. It reads the results the Game Shelf games save here, collects " +
            "nothing, and has no sign-in or ads.", fontSize = 13.sp, color = Palette.muted)
    }
}

/** A row in More: a label, a value, tap to act. */
@Composable
fun SettingRow(label: String, value: String? = null, tag: String, color: Color = Palette.text, chosen: Boolean = false, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().background(if (chosen) Palette.violet.copy(alpha = 0.35f) else Color.Transparent, RoundedCornerShape(10.dp))
        .testTag(tag).semantics { selected = chosen }.clickable(onClick = onClick)
        .padding(vertical = 14.dp, horizontal = if (LocalLayout.current.wide) 8.dp else 0.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), color = color)
        value?.let { Text(it, color = Palette.muted) }
    }
}
