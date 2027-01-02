package com.runmast.quotle.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Mode
import kotlinx.coroutines.launch

/**
 * Who said it: everyone you can guess, grouped by era, with an era rail down the side (as PickerView.swift). No typing
 * needed; search is there for people who know. In Easy mode your clues have already trimmed the list. On a phone, a bottom
 * sheet: swipe it down, or press back, to put it away. On a tablet held upright, a card in the middle.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PickerSheet(model: GameModel, onClose: () -> Unit) {
    if (LocalWide.current) {
        CenterCard("picker", 580.dp, tall = true, onClose) { Box(Modifier.padding(top = 18.dp)) { People(model, beside = false, onClose) } }
        return
    }
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = state, containerColor = Q.sheet, modifier = Modifier.testTag("picker"),
        contentWindowInsets = { WindowInsets(0) }) { People(model, beside = false, onClose) }
}

/** The list itself. [beside]: always open next to the quote (a tablet held sideways) instead of in its own sheet. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun People(model: GameModel, beside: Boolean, onClose: () -> Unit = {}) {
    val game = model.game
    val library = model.library
    val picking = model.picking
    val query = picking.query
    val chosen = picking.chosen
    val focus = LocalFocusManager.current
    val searchBox = remember { FocusRequester() }
    val wide = LocalWide.current
    val keyboard = hasKeyboard()
    val all = game.candidates(library)
    val listed = picking.listed()
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()
    /** Where an era's header is in the list: after the eras above it and their people (one item each, divider included). */
    fun headerIndex(era: String): Int = listed.takeWhile { it.id != era }.sumOf { 1 + it.names.size }

    // With a hardware keyboard on a tablet, just type: the search box is ready without a tap.
    if (wide) LaunchedEffect(keyboard) { if (keyboard) runCatching { searchBox.requestFocus() } }
    DisposableEffect(Unit) { onDispose { model.typing = false } }   // closed with the cursor still in the search box
    var fromKeys by remember { mutableStateOf(false) }
    LaunchedEffect(chosen) {
        // Picked from the keyboard: bring the row into view.
        val era = listed.firstOrNull { chosen in it.names }
        if (fromKeys && era != null) list.animateScrollToItem(maxOf(0, headerIndex(era.id) + 1 + era.names.indexOf(chosen) - 3))
        fromKeys = false
    }

    Column(Modifier.fillMaxSize().then(if (wide && !beside) Modifier else Modifier.imePadding())) {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (!beside) Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Who said it?", style = Q.serif(22.sp), color = Q.gold, modifier = Modifier.weight(1f))
                TextButton(onClick = onClose, modifier = Modifier.testTag("picker-close")) { Text("Close", color = Q.muted) }
            }
            OutlinedTextField(query, onValueChange = { picking.query = it }, singleLine = true,
                modifier = Modifier.fillMaxWidth().then(if (beside) Modifier.padding(top = 14.dp) else Modifier).focusRequester(searchBox)
                    .onFocusChanged { model.typing = it.isFocused }
                    .onPreviewKeyEvent { e ->
                        val step = when (e.key) { Key.DirectionDown -> 1; Key.DirectionUp -> -1; else -> 0 }
                        val enter = e.key == Key.Enter || e.key == Key.NumPadEnter
                        if (step == 0 && !enter) return@onPreviewKeyEvent false
                        if (e.type == KeyEventType.KeyDown) {
                            fromKeys = true
                            if (enter) { if (e.nativeKeyEvent.repeatCount == 0) model.keyReturn() } else model.keyMove(step)
                        }
                        true
                    }.testTag("search"),
                placeholder = { Text("Search ${all.size} ${if (all.size == 1) "person" else "people"}") },
                leadingIcon = { Text("🔍") },
                trailingIcon = { if (query.isNotEmpty()) TextButton(onClick = { picking.query = "" }, modifier = Modifier.testTag("clear-search")) { Text("✕", color = Q.muted) } },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Done),
                // A phone's Done key only puts the keyboard away, as it always has.
                keyboardActions = KeyboardActions(onDone = { if (wide) { fromKeys = true; model.keyReturn() } else defaultKeyboardAction(ImeAction.Done) }),
                shape = RoundedCornerShape(12.dp),
                colors = OutlinedTextFieldDefaults.colors(unfocusedContainerColor = Q.card, focusedContainerColor = Q.card,
                    unfocusedBorderColor = Q.line, focusedBorderColor = Q.gold))
            // Beside the quote, What You Know is already in view and the search box says how many are left.
            if (!beside || game.mode == Mode.hard) Chips(model, all.size)
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            LazyColumn(Modifier.fillMaxSize().testTag("people"), state = list, contentPadding = PaddingValues(bottom = if (chosen == null) 24.dp else 100.dp)) {
                for ((era, names) in listed) {
                    stickyHeader(key = "era-$era") {
                        Text(Eras.label(era).uppercase(), fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.4.sp,
                            color = Q.era(era), modifier = Modifier.fillMaxWidth().background(Q.sheet).padding(horizontal = 16.dp, vertical = 8.dp))
                    }
                    items(names, key = { it }) { name ->
                        val guessed = game.alreadyGuessed(name)
                        val picked = chosen == name
                        Row(Modifier.fillMaxWidth().background(if (picked) Q.gold.copy(alpha = 0.12f) else Color.Transparent)
                            .clickable {
                                // With a hardware keyboard the search box keeps its place, ready for Return.
                                if (model.pick(name) && !(wide && keyboard)) focus.clearFocus()
                            }
                            .semantics { selected = picked }
                            .testTag("person-$name")
                            .padding(start = 16.dp, end = 52.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Monogram(name, 32.dp)
                            Column(Modifier.weight(1f).padding(start = 12.dp)) {
                                Text(name, fontSize = 16.sp, fontWeight = if (picked) FontWeight.SemiBold else FontWeight.Normal,
                                    color = if (guessed) Q.muted else Q.text)
                                Text(if (guessed) "Already guessed" else library.profile(name)?.category ?: "", fontSize = 12.sp, color = Q.muted)
                            }
                            if (picked) Text("✔", color = Q.gold) else if (guessed) Text("✕", color = Q.wine)
                        }
                        HorizontalDivider(color = Q.line.copy(alpha = 0.6f), modifier = Modifier.padding(start = 60.dp))
                    }
                }
                if (listed.isEmpty()) item {
                    val q = query.trim()
                    Text(if (q.isEmpty()) (if (beside) "Nobody left. Look at your clues." else "Nobody left. Close this and look at your clues.")
                         else "Nobody called “$q” is in today's list.",
                        fontSize = 15.sp, color = Q.muted, modifier = Modifier.padding(16.dp))
                }
            }
            if (listed.size > 2 && query.isBlank()) {
                Column(Modifier.align(Alignment.TopEnd).padding(top = 40.dp, end = 4.dp).clip(CircleShape).background(Q.sheet.copy(alpha = 0.9f))
                    .border(1.dp, Q.line, CircleShape).padding(vertical = 6.dp)) {
                    for ((era) in listed) {
                        Text(Eras.short(era), fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Q.era(era),
                            modifier = Modifier.width(38.dp).clickable {
                                model.haptics.select()
                                scope.launch { list.animateScrollToItem(headerIndex(era)) }
                            }.semantics { contentDescription = "Jump to ${Eras.label(era)}" }.testTag("rail-$era")
                                .padding(vertical = 6.dp), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    }
                }
            }
            chosen?.let { name ->
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Q.sheet.copy(alpha = 0.96f))
                    .then(if (wide) Modifier else Modifier.navigationBarsPadding()).padding(horizontal = 16.dp, vertical = 10.dp)) {
                    GoldButton("Guess $name", Modifier.testTag("guess-button")) { model.guess(name) }
                }
            }
        }
    }
}

/** The "What you know" tiles, so you can see why the list got shorter. */
@Composable
private fun Chips(model: GameModel, left: Int) {
    val game = model.game
    val tiles = Knowledge.of(game).filter { it.state != Knowledge.State.unknown }
    Row(Modifier.horizontalScroll(rememberScrollState()).testTag("chips"), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (t in tiles) {
            val ok = t.state == Knowledge.State.match
            Text(if (ok) "${t.text} ✓" else t.text, fontSize = 12.sp, fontWeight = FontWeight.Medium, color = if (ok) Q.good else Q.bad,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.border(1.dp, if (ok) Q.sage else Q.wine.copy(alpha = 0.6f), CircleShape).padding(horizontal = 10.dp, vertical = 5.dp))
        }
        Text(if (game.mode == Mode.easy || game.narrowUsed) "$left left" else "Hard mode: nobody is taken out", fontSize = 12.sp,
            fontWeight = FontWeight.Medium, color = Q.muted,
            modifier = Modifier.border(1.dp, Q.line, CircleShape).padding(horizontal = 10.dp, vertical = 5.dp))
    }
}
