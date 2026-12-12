package com.runmast.gameshelf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.gameshelf.data.CatalogGame
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** The catalog: how many daily games there are, how many are new since your last visit, search and categories. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DiscoverScreen(model: HubModel, list: LazyListState, onDetail: (CatalogGame) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf<String?>(null) }
    var newOnly by rememberSaveable { mutableStateOf(false) }
    var pulling by remember { mutableStateOf(false) }
    val categories = model.catalog.mapNotNull { it.category }.distinct()
    val shown = model.catalog.filter { g ->
        (category == null || g.category == category) && (!newOnly || g.id in model.newGames) &&
            (query.isEmpty() || g.name.contains(query, true) || (g.description ?: "").contains(query, true) || (g.category ?: "").contains(query, true))
    }
    PullToRefreshBox(pulling, onRefresh = { pulling = true; model.loadCatalog().invokeOnCompletion { pulling = false } }, Modifier.fillMaxSize().testTag("discover")) {
        LazyColumn(Modifier.fillMaxSize(), list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp)) {
            item { BigTitle("Discover", Modifier.padding(top = 8.dp, bottom = 8.dp)) }
            item {
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().testTag("search"), singleLine = true,
                    placeholder = { Text("Search games") }, shape = RoundedCornerShape(24.dp),
                    trailingIcon = { if (query.isNotEmpty()) TextButton({ query = "" }, Modifier.testTag("search-clear")) { Text("Clear") } },
                    colors = OutlinedTextFieldDefaults.colors(unfocusedContainerColor = Palette.raised, focusedContainerColor = Palette.raised,
                        unfocusedBorderColor = Color.Transparent))
            }
            item {
                Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatTile("${model.catalog.size}", "daily games", Modifier.weight(1f))
                    StatTile("${model.newGames.size}", newLabel(model), Modifier.weight(1f).testTag("new-count")
                        .clickable(enabled = model.newGames.isNotEmpty()) { newOnly = !newOnly; model.haptics.select() }, highlight = newOnly)
                    StatTile("${model.shelf.size}", "on your shelf", Modifier.weight(1f))
                }
            }
            item {
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Chip("All", category == null) { category = null; model.haptics.select() }
                    for (c in categories) Chip(c, category == c) { category = c; model.haptics.select() }
                }
            }
            if (shown.isEmpty()) item {
                Text(if (query.isEmpty()) "No games here." else "No game matches “$query”.", Modifier.padding(vertical = 12.dp), color = Palette.muted)
            }
            items(shown, key = { it.id }) { g -> CatalogRow(model, g, onDetail) }
            item { Text("The list is gameshelf.co's catalog, updated as new games are found.", Modifier.padding(top = 12.dp), fontSize = 13.sp, color = Palette.muted) }
        }
    }
}

private fun newLabel(model: HubModel): String {
    if (model.previousVisit <= 0) return "new"
    return "new since " + Instant.ofEpochMilli(model.previousVisit).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("EEE", Locale.US))
}

@Composable
private fun Chip(title: String, selected: Boolean, onClick: () -> Unit) {
    Text(title, Modifier.testTag("chip-$title").semantics { this.selected = selected }
        .background(if (selected) Palette.violet else Palette.raised, RoundedCornerShape(50)).clickable(onClick = onClick)
        .padding(horizontal = 12.dp, vertical = 7.dp), fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
        color = if (selected) Color.White else Color(0xFFCCCCCC))
}

@Composable
private fun CatalogRow(model: HubModel, g: CatalogGame, onDetail: (CatalogGame) -> Unit) {
    val on = model.onShelf(g.id)
    Column {
        Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(Modifier.weight(1f).testTag("catalog-${g.id}").clickable { onDetail(g) }, verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                GameIcon(g.shelfGame)
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(g.name, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        if (g.id in model.newGames) Text("NEW", Modifier.background(Palette.gold, RoundedCornerShape(4.dp)).padding(horizontal = 4.dp),
                            fontSize = 9.sp, fontWeight = FontWeight.Black, color = Palette.ink)
                    }
                    Text(g.description ?: g.category ?: "", fontSize = 13.sp, color = Palette.muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            Box(Modifier.size(34.dp).background(if (on) Palette.good else Palette.raised, CircleShape).testTag("toggle-${g.id}")
                .semantics { contentDescription = if (on) "Remove ${g.name} from your shelf" else "Add ${g.name} to your shelf" }
                .clickable {
                    model.haptics.select()
                    if (on) model.remove(g.id) else model.add(g.id, fromDiscover = true)
                    model.toast = if (on) "${g.name} is off your shelf." else "${g.name} is on your shelf."
                }, contentAlignment = Alignment.Center) {
                Text(if (on) "✓" else "+", fontWeight = FontWeight.Black, fontSize = 17.sp, color = if (on) Palette.ink else Palette.lavender)
            }
        }
        HorizontalDivider(color = Palette.line)
    }
}

/** A game from the catalog: what it is, and buttons to play it or shelve it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CatalogSheet(model: HubModel, game: CatalogGame, onClose: () -> Unit) {
    ModalBottomSheet(onClose, Modifier.testTag("catalog-detail"), containerColor = Palette.ink) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                GameIcon(game.shelfGame, 60.dp)
                Column(Modifier.weight(1f)) {
                    Text(game.name, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                    Text(game.facts, fontSize = 14.sp, color = Palette.muted)
                }
                TextButton(onClose, Modifier.testTag("catalog-done")) { Text("Done") }
            }
            Text(game.description ?: "No description yet. It's a daily game: play it once a day, then share or paste its result on Today.")
            runCatching { java.net.URI(game.url).host }.getOrNull()?.let { Text(it, fontSize = 13.sp, color = Palette.muted) }
            val on = model.onShelf(game.id)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                VioletButton("Play", { model.open(game.id) }, Modifier.weight(1f).height(48.dp), tag = "catalog-play")
                QuietButton(if (on) "On your shelf ✓" else "Add to shelf", {
                    if (on) model.remove(game.id) else model.add(game.id, fromDiscover = true)
                    model.toast = if (on) "${game.name} is off your shelf." else "${game.name} is on your shelf."
                }, Modifier.weight(1f).height(48.dp), tag = "catalog-shelf")
            }
        }
    }
}
