package com.runmast.quotle.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Guess
import com.runmast.quotle.engine.Quote
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.services.Voice
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Duration
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.max
import kotlin.math.sin
import kotlin.random.Random

/** Debug builds only: the tap test breaks a control on purpose to prove it notices. */
object DebugSwitches { var broken: String? = null }

enum class MenuItem { HowTo, Practice, Mode, Reminder, Haptics, Achievements, About }

@Composable
fun GameScreen(model: GameModel, voice: Voice, onStats: () -> Unit, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit, onLink: (String) -> Unit) {
    var confirmGiveUp by remember { mutableStateOf(false) }
    // Holds the focus when no box or button has it. Without it, Android spends the first Return after a touch on
    // choosing something to focus, and the next one presses it. It draws nothing and screen readers don't see it.
    val keys = remember { FocusRequester() }
    RoomBackground {
        BoxWithConstraints(Modifier.fillMaxSize().focusRequester(keys).onKeyEvent { e ->
            val enter = e.key == Key.Enter || e.key == Key.NumPadEnter
            if (enter && e.type == KeyEventType.KeyDown && e.nativeKeyEvent.repeatCount == 0) model.returnPressed()
            enter
        }.focusTarget().pointerInput(keys) {
            // Tab gives the focus to a button and the next touch takes it away again, leaving nobody to hear Return: take it
            // back as the touch lands. Only watches: the touch still does what it was going to.
            awaitPointerEventScope {
                while (true) {
                    val down = awaitPointerEvent(PointerEventPass.Initial).type == PointerEventType.Press
                    if (down && !model.typing) runCatching { keys.requestFocus() }
                }
            }
        }.systemBarsPadding()) {
            val layout = GameLayout(maxWidth, maxHeight)
            // Beside the quote the search box takes the focus instead (Picker.kt).
            LaunchedEffect(layout.sideBySide, model.game.over, model.showPicker, model.showFinish) {
                if (!layout.sideBySide || model.game.over) runCatching { keys.requestFocus() }
            }
            SideEffect { model.listBeside = layout.sideBySide }
            // Turned upright with a guess half made: open the list so it's still in front of you.
            var wasSideBySide by rememberSaveable { mutableStateOf(layout.sideBySide) }
            LaunchedEffect(layout.sideBySide) {
                if (wasSideBySide && !layout.sideBySide && !model.game.over && model.picking.started) model.showPicker = true
                wasSideBySide = layout.sideBySide
            }
            if (layout.sideBySide) {
                // Sideways on a tablet: the quote and what you know on the left, the list of people on the right.
                Column(Modifier.align(Alignment.TopCenter).width(layout.quoteWidth + GameLayout.GAP.dp + layout.peopleWidth).fillMaxHeight(),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Header(model, onStats, onTrophy, onMenu)
                    if (model.isPractice) PracticeBar(model)
                    Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = Arrangement.spacedBy(GameLayout.GAP.dp)) {
                        Column(Modifier.width(layout.quoteWidth).fillMaxHeight().verticalScroll(rememberScrollState()).padding(bottom = 24.dp),
                            verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            QuoteAndClues(model, voice, layout)
                            if (!model.game.over) QuillButtons(model)
                        }
                        Column(Modifier.width(layout.peopleWidth).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (model.game.over) Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(top = 10.dp, bottom = 24.dp),
                                verticalArrangement = Arrangement.spacedBy(14.dp)) {
                                Finished(model)
                                // Not behind the results, which show the same story.
                                if (!model.showFinish) StorySection(model, onLink, Modifier)
                            } else {
                                Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 10.dp).heightIn(min = 40.dp),
                                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                    TriesDots(model.game, Modifier.weight(1f))
                                    QuillCount(model)
                                    if (model.game.guesses.isNotEmpty()) GiveUpButton(Modifier) { confirmGiveUp = true }
                                }
                                Box(Modifier.fillMaxWidth().weight(1f).padding(bottom = 12.dp).clip(RoundedCornerShape(18.dp)).background(Q.sheet)
                                    .border(1.dp, Q.line, RoundedCornerShape(18.dp))) { People(model, beside = true) }
                            }
                        }
                    }
                }
            } else {
                // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
                Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), contentAlignment = Alignment.TopCenter) {
                    Column(Modifier.then(if (layout.wide) Modifier.width(layout.quoteWidth + 32.dp).padding(top = layout.topGap) else Modifier.fillMaxWidth())
                        .padding(horizontal = 16.dp).padding(bottom = 24.dp),
                        verticalArrangement = Arrangement.spacedBy(if (layout.wide) 18.dp else 14.dp)) {
                        Header(model, onStats, onTrophy, onMenu)
                        if (model.isPractice) PracticeBar(model)
                        QuoteAndClues(model, voice, layout)
                        if (model.game.over) Finished(model) else Controls(model, onGiveUp = { confirmGiveUp = true })
                    }
                }
                // Beside the quote (a tablet sideways) the list is already on screen, so it doesn't open on its own.
                if (model.showPicker) PickerSheet(model, onClose = { model.showPicker = false })
            }
        }
        ToastView(model.toast, Modifier.align(Alignment.TopCenter).systemBarsPadding().padding(top = 4.dp))
        GoldLeaf(model.celebrate, model.game.attempts == 1)
    }
    model.mixup?.let { name -> MixupCard(name, model.game.quote) { model.mixup = null } }
    if (confirmGiveUp) {
        AlertDialog(onDismissRequest = { confirmGiveUp = false }, modifier = Modifier.testTag("give-up-dialog"),
            title = { Text("Give up today's quote?") },
            text = { Text("It counts as a loss and ends your streak.") },
            confirmButton = { TextButton(onClick = { confirmGiveUp = false; model.giveUp() }, modifier = Modifier.testTag("confirm-give-up")) {
                Text("Give up and see who said it", color = Q.bad) } },
            dismissButton = { TextButton(onClick = { confirmGiveUp = false }, modifier = Modifier.testTag("keep-guessing")) { Text("Keep guessing") } })
    }
}

/** The quote, what the guesses have told you, and the clues. */
@Composable
private fun QuoteAndClues(model: GameModel, voice: Voice, layout: GameLayout) {
    QuoteCard(model.game.quote, model.inkKey, animate = !model.game.hasStarted && !model.game.over, voice, model, layout)
    if (model.game.guesses.isNotEmpty() || model.flipping != null) KnowCard(model)
    ClueCard(model.game)
}

@Composable
private fun Header(model: GameModel, onStats: () -> Unit, onTrophy: () -> Unit, onMenu: (MenuItem) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        // On a tablet, as wide as the two buttons on the right, so the title sits in the middle.
        Box(if (LocalWide.current) Modifier.width(90.dp) else Modifier) {
            var open by remember { mutableStateOf(false) }
            Box(Modifier.size(42.dp).clip(CircleShape).background(Color.White.copy(alpha = if (open) 0.14f else 0.06f))
                .clickable { if (DebugSwitches.broken != "menu") open = true }.semantics { contentDescription = "Menu" }.testTag("menu"),
                contentAlignment = Alignment.Center) {
                Icon(Icons.Default.Menu, null, tint = Q.muted)
            }
            DropdownMenu(open, onDismissRequest = { open = false }) {
                for ((text, tag, which) in listOf(Triple("How to play", "menu-how", MenuItem.HowTo),
                        Triple("Play an earlier quote", "menu-practice", MenuItem.Practice),
                        Triple("Easy / Hard", "menu-mode", MenuItem.Mode), Triple("Daily reminder", "menu-reminder", MenuItem.Reminder))) {
                    DropdownMenuItem(text = { Text(text) }, onClick = { open = false; onMenu(which) }, modifier = Modifier.testTag(tag))
                }
                DropdownMenuItem(text = { Text("Vibration") }, onClick = { onMenu(MenuItem.Haptics) },
                    trailingIcon = { Text(if (model.store.hapticsOn) "On" else "Off", color = Q.gold) },
                    modifier = Modifier.testTag("menu-haptics"))
                DropdownMenuItem(text = { Text("Achievements") }, onClick = { open = false; onMenu(MenuItem.Achievements) }, modifier = Modifier.testTag("menu-achievements"))
                DropdownMenuItem(text = { Text("About Quotle") }, onClick = { open = false; onMenu(MenuItem.About) }, modifier = Modifier.testTag("menu-about"))
            }
        }
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
            Text("Quotle", style = Q.serif(30.sp), color = Q.gold)
            val day = model.game.day.date.format(DateTimeFormatter.ofPattern("MMM d", Locale.US)).uppercase()
            Text("$day · #${model.game.quote.number} · ${model.game.mode.label.uppercase()}", fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold, color = Q.muted, letterSpacing = 1.2.sp)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            CircleButton("🏆", "Leaderboards", "leaderboards", onTrophy)
            CircleButton(if (model.streak > 0) "🔥" else "📊", "Statistics", "stats", onStats)
        }
    }
}

@Composable
private fun CircleButton(glyph: String, label: String, tag: String, onClick: () -> Unit) {
    Box(Modifier.size(42.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.06f)).clickable(onClick = onClick)
        .semantics { contentDescription = label; role = Role.Button }.testTag(tag), contentAlignment = Alignment.Center) {
        Text(glyph, fontSize = 17.sp)
    }
}

@Composable
private fun PracticeBar(model: GameModel) {
    Row(Modifier.fillMaxWidth().card().padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("🕘  Practice · doesn't count", color = Q.gold, fontSize = 14.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
        TextButton(onClick = { model.backToToday() }, modifier = Modifier.testTag("back-to-today")) {
            Text("Back to today", color = Q.gold, fontWeight = FontWeight.Bold)
        }
    }
}

// The quote

/** The quote on warm paper. A new quote inks in a word at a time; hold it to hear it read aloud. */
@Composable
private fun QuoteCard(quote: Quote, inkKey: Int, animate: Boolean, voice: Voice, model: GameModel, layout: GameLayout) {
    val words = remember(quote.number) { quote.shownText.split(" ") }
    var shown by remember(quote.number) { mutableIntStateOf(Int.MAX_VALUE) }
    LaunchedEffect(inkKey, quote.number) {
        if (!animate || (layout.wide && model.inkedKey == inkKey)) { shown = Int.MAX_VALUE; return@LaunchedEffect }
        model.inkedKey = inkKey
        shown = 0
        for (i in words.indices) {
            delay(55)
            shown = i + 1
            if (i < 40) model.haptics.tick(i)
        }
        shown = Int.MAX_VALUE
    }
    val text = buildAnnotatedString {
        words.forEachIndexed { i, w ->
            withStyle(SpanStyle(color = if (i >= shown) Color.Transparent else Q.inkOnPaper)) { append(w) }
            if (i < words.size - 1) append(" ")
        }
    }
    Box(Modifier.fillMaxWidth().padding(top = 10.dp)) {
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Brush.verticalGradient(listOf(Q.paperTop, Q.paperDeep)))
            .pointerInput(quote.number) { detectTapGestures(onLongPress = { voice.toggle(quote.shownText) }) }
            .semantics { onLongClick("Read aloud") { voice.toggle(quote.shownText); true } }
            .testTag("quote-card")
            .padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 14.dp)) {
            // The layout's size is the finished one, so WideText's growth is taken back out.
            val size = layout.quoteSize(words.size) / if (layout.wide) GameLayout.TEXT else 1f
            Text(text, style = Q.serif(size.sp, FontWeight.Medium).copy(fontStyle = FontStyle.Italic, lineHeight = if (layout.wide) (size * 1.34f).sp else 30.sp),
                modifier = Modifier.semantics { contentDescription = quote.shownText }.testTag("quote"))
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${categoryIcon(quote.category)} ${quote.category}", fontSize = 12.sp, fontWeight = FontWeight.Medium,
                    color = Color(0xFF5A4535), modifier = Modifier.clip(CircleShape).background(Color.Black.copy(alpha = 0.07f))
                        .padding(horizontal = 9.dp, vertical = 4.dp))
                Spacer(Modifier.weight(1f))
                Text(if (voice.speaking) "🔊 reading" else "🔈 hold to hear", fontSize = 12.sp, color = Color(0xFF735C47),
                    modifier = Modifier.semantics { contentDescription = if (voice.speaking) "Reading aloud" else "Hold the quote to hear it" }.testTag("speaker"))
            }
        }
        Text("“", style = Q.serif(64.sp), color = Q.wine, modifier = Modifier.offset(x = 12.dp, y = (-26).dp))
    }
}

// What you know

@Composable
private fun KnowCard(model: GameModel) {
    val game = model.game
    Column(Modifier.fillMaxWidth().card().padding(14.dp).testTag("know-card"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("WHAT YOU KNOW", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.4.sp, color = Q.muted)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (t in Knowledge.of(game, model.flipping?.guess)) KnowTile(t, Modifier.weight(1f))
        }
        game.guesses.withIndex().reversed().forEach { (i, g) ->
            val f = model.flipping
            GuessRow(g, if (f != null && f.guess == g && i == game.guesses.size - 1) f.shown else 3)
        }
    }
}

/** What the guesses so far say about the answer, as three tiles. */
object Knowledge {
    enum class State { unknown, match, miss }
    data class Tile(val text: String, val state: State)

    fun of(game: Game, pending: Guess? = null): List<Tile> {
        // A guess whose tiles are still turning over doesn't count yet.
        val guesses = game.guesses.filter { it != pending }
        val q = game.quote
        fun pick(matched: (Guess) -> Boolean, known: String, unknown: String, not: (Guess) -> String): Tile = when {
            guesses.any(matched) -> Tile(known, State.match)
            guesses.isNotEmpty() -> Tile(not(guesses.last()), State.miss)
            else -> Tile(unknown, State.unknown)
        }
        return listOf(
            // Gender is one of two in the game's data, so any guess, right or wrong, tells you the answer's.
            if (guesses.isEmpty()) Tile("Who?", State.unknown) else Tile(if (q.gender == "Male") "♂ A man" else "♀ A woman", State.match),
            pick({ it.categoryMatch }, q.category, "Field?") { "Not ${it.category}" },
            pick({ it.periodMatch }, q.period, "When?") { "Not ${it.period}" },
        )
    }
}

@Composable
private fun KnowTile(t: Knowledge.Tile, modifier: Modifier) {
    val shape = RoundedCornerShape(10.dp)
    val (fg, bg, border) = when (t.state) {
        Knowledge.State.match -> Triple(Q.good, Q.sage.copy(alpha = 0.18f), Q.sage)
        Knowledge.State.miss -> Triple(Q.bad, Q.wine.copy(alpha = 0.15f), Q.wine.copy(alpha = 0.6f))
        Knowledge.State.unknown -> Triple(Q.muted.copy(alpha = 0.7f), Color.Black.copy(alpha = 0.15f), Q.line)
    }
    Box(modifier.heightIn(min = 36.dp).clip(shape).background(bg).border(1.dp, border, shape), contentAlignment = Alignment.Center) {
        Text(t.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = fg, maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 4.dp))
    }
}

@Composable
private fun GuessRow(guess: Guess, shown: Int) {
    Column {
        Box(Modifier.fillMaxWidth().height(1.dp).background(Q.line))
        Row(Modifier.fillMaxWidth().padding(top = 8.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(if (guess.correct) "✔" else "✖", color = if (guess.correct) Q.sage else Q.wine, fontSize = 14.sp)
            Text(guess.author, fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = Q.text, maxLines = 1,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Chip(if (guess.gender == "Male") "♂" else "♀", guess.correct || guess.genderMatch, 0 < shown, null)
            Chip(guess.category, guess.correct || guess.categoryMatch, 1 < shown, null)
            Chip(guess.period, guess.correct || guess.periodMatch, 2 < shown, Q.era(guess.period))
        }
    }
}

@Composable
private fun Chip(text: String, ok: Boolean, up: Boolean, underline: Color?) {
    val turn by animateFloatAsState(if (up) 0f else 90f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMediumLow), label = "flip")
    Column(Modifier.graphicsLayer { rotationX = turn }, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(if (up) text else " ", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
            color = if (ok) Q.good else Q.bad,
            modifier = Modifier.clip(CircleShape).background(if (!up) Q.line else if (ok) Q.sage.copy(alpha = 0.2f) else Q.wine.copy(alpha = 0.18f))
                .padding(horizontal = 7.dp, vertical = 4.dp))
        if (up && underline != null) Box(Modifier.padding(top = 1.dp).width(24.dp).height(2.dp).clip(CircleShape).background(underline))
    }
}

// Clues

@Composable
private fun ClueCard(game: Game) {
    if (game.over) return
    val lines = buildList {
        if (game.showsFact) game.quote.hint?.let { add("💡" to it) }
        if (game.showsPlace) game.placeLine?.let { add("📍" to it) }
        game.firstLetter?.let { add("🔤" to "Their name starts with $it.") }
        game.narrowList?.let { add("👥" to "It's one of these: ${it.joinToString(", ")}.") }
    }
    if (lines.isEmpty()) return
    val shape = RoundedCornerShape(16.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(Q.gold.copy(alpha = 0.09f)).border(1.dp, Q.gold.copy(alpha = 0.35f), shape)
        .padding(14.dp).testTag("clues"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for ((icon, text) in lines) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(icon, fontSize = 16.sp)
            Text(text, fontSize = 14.5.sp, color = Q.text)
        }
    }
}

// Playing

@Composable
private fun Controls(model: GameModel, onGiveUp: () -> Unit) {
    val game = model.game
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        QuillButtons(model)
        GoldButton("Who said it?", Modifier.testTag("who-said-it")) { model.openPicker() }
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            TriesDots(game, Modifier.weight(1f))
            QuillCount(model)
        }
        if (game.guesses.isNotEmpty()) GiveUpButton(Modifier.align(Alignment.CenterHorizontally), onGiveUp)
    }
}

@Composable
private fun QuillButtons(model: GameModel) {
    val game = model.game
    if (!game.firstLetterUsed || !game.narrowUsed) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        HoldToSpend("First letter", Game.FIRST_LETTER_COST, game.firstLetterUsed, "quill-letter", model, Modifier.weight(1f)) { model.spendFirstLetter() }
        HoldToSpend("Down to five", Game.NARROW_COST, game.narrowUsed, "quill-five", model, Modifier.weight(1f)) { model.spendNarrow() }
    }
}

@Composable
private fun QuillCount(model: GameModel) {
    Text("✒ ${model.quills} ${if (model.quills == 1) "quill" else "quills"}", fontSize = 14.sp, fontWeight = FontWeight.Medium,
        color = Q.muted, modifier = Modifier.testTag("quills"))
}

@Composable
private fun GiveUpButton(modifier: Modifier, onGiveUp: () -> Unit) {
    TextButton(onClick = onGiveUp, modifier = modifier.testTag("give-up")) { Text("Give up", color = Q.muted, fontSize = 15.sp) }
}

@Composable
private fun TriesDots(game: Game, modifier: Modifier) {
    Row(modifier.semantics(mergeDescendants = true) {}.testTag("tries"), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (i in 0 until Quotle.TRIES) {
            val c = if (i < game.guesses.size) (if (game.guesses[i].correct) Q.sage else Q.wine) else Q.line
            Box(Modifier.size(11.dp).clip(CircleShape).background(c))
        }
        Text("${game.triesLeft} ${if (game.triesLeft == 1) "try" else "tries"} left", fontSize = 14.sp, fontWeight = FontWeight.Medium,
            color = Q.muted, modifier = Modifier.padding(start = 4.dp))
    }
}

/** A clue button you hold to spend a quill, so nothing is spent by accident. A quick tap explains. */
@Composable
private fun HoldToSpend(title: String, cost: Int, used: Boolean, tag: String, model: GameModel, modifier: Modifier, spend: () -> Unit) {
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    val holdMs = 700L
    val quills = "$cost ${if (cost == 1) "quill" else "quills"}"
    fun explain() { model.say(if (used) "Already used today." else "Hold to spend $quills.", GameModel.Toast.Tone.info); model.haptics.nudge() }
    Column(modifier.heightIn(min = 54.dp).card().graphicsLayer { alpha = if (used) 0.45f else 1f }
        .pointerInput(used, tag) {
            awaitEachGesture {
                awaitFirstDown()
                var ring: Job? = null
                if (!used) ring = scope.launch {
                    launch { progress.snapTo(0f); progress.animateTo(1f, tween(holdMs.toInt(), easing = LinearEasing)) }
                    for (step in 1..2) { delay(230); model.haptics.charge(step) }
                }
                val start = System.currentTimeMillis()
                val up = withTimeoutOrNull(holdMs) { waitForUpOrCancellation() }
                ring?.cancel(); scope.launch { progress.animateTo(0f, tween(200)) }
                if (up != null) {
                    if (System.currentTimeMillis() - start < 400) explain()
                } else {
                    if (!used) spend()
                    waitForUpOrCancellation()
                }
            }
        }
        .semantics {
            role = Role.Button
            contentDescription = "$title, $quills"
            stateDescription = if (used) "used" else ""
            onClick("Explain") { explain(); true }
            onLongClick("Spend $quills") { if (!used) spend(); true }
        }
        .testTag(tag)
        .padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(16.dp)) {
                val w = 2.5.dp.toPx()
                drawArc(Q.line, 0f, 360f, false, style = Stroke(w))
                drawArc(Q.gold, -90f, 360f * progress.value, false, style = Stroke(w, cap = StrokeCap.Round))
            }
            Text(quills, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Q.gold, modifier = Modifier.padding(start = 5.dp))
        }
        Text(if (used) "$title · used" else title, fontSize = 12.5.sp, color = Q.muted)
    }
}

@Composable
private fun Finished(model: GameModel) {
    val game = model.game
    Column(verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth().card().padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Monogram(game.quote.name, 44.dp)
            Column(Modifier.padding(start = 12.dp)) {
                Text(game.quote.name, style = Q.serif(20.sp), color = Q.text, modifier = Modifier.testTag("finished-answer"))
                Text(if (game.won) "Got it in ${game.attempts}" else if (game.gaveUp) "You gave up" else "Not this time", fontSize = 14.sp, color = Q.muted)
            }
        }
        GoldButton("The story behind it", Modifier.testTag("see-story")) { model.showFinish = true }
        if (!model.isPractice) Countdown()
    }
}

@Composable
fun Countdown() {
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) { while (true) { delay(1000); now = LocalDateTime.now() } }
    val s = Duration.between(now, now.toLocalDate().plusDays(1).atStartOfDay()).seconds
    Text("Next quote in ${s / 3600}h ${s % 3600 / 60}m ${s % 60}s", fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Q.muted,
        modifier = Modifier.testTag("countdown"))
}

@Composable
private fun ToastView(toast: GameModel.Toast?, modifier: Modifier) {
    AnimatedVisibility(toast != null, modifier, enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut()) {
        val t = toast ?: return@AnimatedVisibility
        Text(t.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            color = when (t.tone) { GameModel.Toast.Tone.bad -> Q.bad; GameModel.Toast.Tone.good -> Q.good; else -> Q.text },
            modifier = Modifier.clip(CircleShape).background(Color(0xF02A2320)).border(1.dp, Color.White.copy(alpha = 0.1f), CircleShape)
                .padding(horizontal = 16.dp, vertical = 10.dp).testTag("toast"))
    }
}

// Popular mix-up!

/** A wrong guess that's a famous misattribution: stamped, a clue, and no try used. */
@Composable
private fun MixupCard(name: String, quote: Quote, close: () -> Unit) {
    val stamp = remember { Animatable(0f) }
    LaunchedEffect(name) { delay(100); stamp.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessMediumLow)) }
    // Return puts it away too, on a hardware keyboard.
    val keys = remember { FocusRequester() }
    val keyboard = hasKeyboard()
    androidx.compose.ui.window.Dialog(onDismissRequest = close) { WideText {
        LaunchedEffect(keyboard) { if (keyboard) runCatching { keys.requestFocus() } }
        Column(Modifier.widthIn(max = 480.dp).fillMaxWidth()
            .onKeyEvent { if (it.type == KeyEventType.KeyDown && (it.key == Key.Enter || it.key == Key.NumPadEnter)) { close(); true } else false }
            .then(if (keyboard) Modifier.focusRequester(keys).focusable() else Modifier).clip(RoundedCornerShape(22.dp))
            .background(Brush.verticalGradient(listOf(Color(0xFF2E2520), Color(0xFF231C18))))
            .border(1.dp, Q.gold.copy(alpha = 0.8f), RoundedCornerShape(22.dp)).padding(22.dp).testTag("mixup"),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("POPULAR MIX-UP!", fontSize = 14.sp, fontWeight = FontWeight.Black, letterSpacing = 2.sp, color = Color(0xFFE68C8C),
                modifier = Modifier.rotate(-6f).scale(1.8f - 0.8f * stamp.value).graphicsLayer { alpha = stamp.value }
                    .border(2.dp, Q.wine, RoundedCornerShape(6.dp)).padding(horizontal = 12.dp, vertical = 6.dp))
            Text("Not $name", style = Q.serif(23.sp), color = Q.text, textAlign = TextAlign.Center)
            Text("This line gets pinned on $name, but it isn't theirs.", fontSize = 15.sp, color = Q.text.copy(alpha = 0.85f), textAlign = TextAlign.Center)
            Text("Clue: the real author is from ${if (quote.period == "Ancient") "ancient times" else "the ${quote.period}"}.",
                fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Q.gold, textAlign = TextAlign.Center)
            Text("✓ That guess doesn't use a try", fontSize = 13.sp, color = Q.sage)
            GoldButton("Keep guessing", Modifier.padding(top = 4.dp).testTag("mixup-close"), close)
        }
    } }
}

// The win

/** Gold leaf drifting down on a win; a first-try win throws more of it. */
@Composable
private fun GoldLeaf(trigger: Int, firstTry: Boolean) {
    val t = remember { Animatable(2.7f) }
    LaunchedEffect(trigger) { if (trigger > 0) { t.snapTo(0f); t.animateTo(2.6f, tween(2600, easing = LinearEasing)) } }
    if (t.value >= 2.6f) return
    Canvas(Modifier.fillMaxSize()) {
        val rng = Random(trigger * 1013)
        val time = t.value
        val d = density
        repeat(if (firstTry) 150 else 80) {
            val x0 = rng.nextFloat() * this.size.width
            val fall = (140 + rng.nextInt(260)) * d
            val sway = (rng.nextInt(60) - 30) * d
            val spin = rng.nextInt(628) / 100f
            val w = (4 + rng.nextInt(7)) * d; val h = (3 + rng.nextInt(5)) * d
            val y = -20 * d + fall * time + 40 * d * time * time
            val x = x0 + sin(time * 3 + spin) * sway
            val bright = rng.nextInt(3) == 0
            translate(x, y) {
                rotate(Math.toDegrees((spin + time * 2).toDouble()).toFloat(), pivot = Offset.Zero) {
                    drawRect((if (bright) Color(0xFFFFE080) else Q.gold).copy(alpha = max(0f, 1 - time / 2.6f)),
                        topLeft = Offset(-w / 2, -h / 2), size = Size(w, h))
                }
            }
        }
    }
}
