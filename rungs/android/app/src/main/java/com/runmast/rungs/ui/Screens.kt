package com.runmast.rungs.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.runmast.rungs.data.Store
import com.runmast.rungs.engine.DayKey
import com.runmast.rungs.engine.DayResult
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Kind
import com.runmast.rungs.engine.Puzzle
import com.runmast.rungs.engine.PuzzleBook
import com.runmast.rungs.engine.Rungs
import com.runmast.rungs.engine.Schedule
import com.runmast.rungs.engine.Stats
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** A sheet up from the bottom on a phone; on a tablet a card in the middle of the screen, not a sheet stretched along the bottom. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CardOrSheet(tag: String, onClose: () -> Unit, content: @Composable () -> Unit) {
    if (LocalWide.current) {
        val maxH = (LocalConfiguration.current.screenHeightDp * 0.9f).dp
        Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(Modifier.widthIn(max = 520.dp).fillMaxWidth(0.9f).heightIn(max = maxH).clip(RoundedCornerShape(28.dp))
                .background(RungsColors.sheet).padding(top = 24.dp).testTag(tag)) { content() }
        }
    } else {
        ModalBottomSheet(onDismissRequest = onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = RungsColors.sheet, modifier = Modifier.testTag(tag)) {
            // Compose's sheet ignores Escape on a hardware keyboard, so it listens for the key itself, holding the focus so
            // the key arrives. (Game Shelf's fix.)
            val keys = remember { FocusRequester() }
            LaunchedEffect(Unit) { runCatching { keys.requestFocus() } }
            Box(Modifier.onPreviewKeyEvent {
                (it.key == Key.Escape).also { esc -> if (esc && it.type == KeyEventType.KeyDown) onClose() }
            }.focusRequester(keys).focusTarget()) { content() }
        }
    }
}

// The results sheet (mock-up 3)

@Composable
fun FinishSheet(model: GameModel, reminderOn: Boolean, onReminder: (Boolean) -> Unit, onShare: () -> Unit, onTrophy: () -> Unit,
                onStats: () -> Unit, onClose: () -> Unit) {
    CardOrSheet("finish", onClose) {
        val game = model.game
        val stats = model.store.stats
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 22.dp).padding(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            val name = if (game.tutorial) "PRACTICE LADDER" else "RUNGS #${game.puzzleNumber}"
            Text("$name · ${if (game.won) "CLIMBED IN ${game.tries}" else "OUT OF TRIES"}", fontSize = 13.sp, fontWeight = FontWeight.Bold,
                letterSpacing = 1.5.sp, color = RungsColors.muted)
            Text(game.puzzle.stackName, fontFamily = TitleFont, fontWeight = FontWeight.Bold, fontSize = 32.sp, color = RungsColors.cream,
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp).testTag("answer-name"))
            game.puzzle.ladder?.takeIf { it.isNotEmpty() }?.let {
                Text(it, fontSize = 13.5.sp, color = RungsColors.goldDeep, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
            }
            AnswerLadder(game.puzzle, Modifier.padding(top = 16.dp))
            Text(game.grid, fontSize = 24.sp, modifier = Modifier.padding(top = 14.dp))
            Text(if (!game.won) "Here's how it climbs, top rung first."
                 else "Solved in ${game.tries} ${if (game.tries == 1) "try" else "tries"}${if (game.usedHelp) ", with a hint." else "."}",
                fontSize = 14.sp, color = RungsColors.muted, modifier = Modifier.padding(top = 4.dp))

            Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                when {
                    game.tutorial -> InfoRow("🎓", "That's how Rungs works", "Every day there's a new ladder. Your stats start with today's.")
                    game.practice -> InfoRow("🕘", "Practice game", "Doesn't change your stats, streak or leaderboards")
                    else -> {
                        val s = model.standing
                        InfoRow("🏆", "Today's leaderboard",
                            if (s != null) "Google Play Games · ${s.players} players" else "Google Play Games · fewest tries",
                            trailing = { if (s != null) Text("Top ${s.topPercent}%", color = RungsColors.goodText, fontWeight = FontWeight.Bold) },
                            modifier = Modifier.clickable(onClick = onTrophy).testTag("finish-leaderboard"))
                        val n = stats.currentStreak
                        val best = stats.maxStreak
                        val days = if (best == 1) "day" else "days"
                        InfoRow("🔥", if (n == 0) "No streak right now" else if (n == 1) "1-day streak" else "$n-day streak",
                            if (n == 0) (if (best > 0) "Best: $best $days. Climb tomorrow's to start again." else "Climb tomorrow's to start one.")
                            else "Best: $best $days",
                            modifier = Modifier.clickable(onClick = onStats).testTag("finish-streak"))
                        InfoRow("📚", if (model.savedForShelf) "Saved for Game Shelf" else "Not saved for Game Shelf",
                            if (model.savedForShelf) "Game Shelf reads it from here, no copying or pasting" else "Rungs couldn't save it on this device",
                            trailing = { Text(if (model.savedForShelf) "✓" else "!", color = if (model.savedForShelf) RungsColors.goodText else RungsColors.gold,
                                fontWeight = FontWeight.Bold) })
                        if (game.won || reminderOn) InfoRow("⏰", "Remind me tomorrow", "Only if you haven't played yet",
                            trailing = { Switch(reminderOn, onCheckedChange = onReminder, modifier = Modifier.testTag("reminder-switch")) })
                    }
                }
            }
            if (game.tutorial) {
                GoldButton("Play today's puzzle →", Modifier.padding(top = 16.dp).testTag("play-today-finish")) { onClose(); model.backToToday() }
            } else {
                GoldButton("Share result", Modifier.padding(top = 16.dp).testTag("share"), onClick = onShare)
            }
            TextButton(onClick = onClose, modifier = Modifier.padding(top = 4.dp).testTag("close-finish")) {
                Text("Back to the ladder", color = RungsColors.muted, fontSize = 16.sp)
            }
            if (game.counts) Countdown()
        }
    }
}

@Composable
private fun InfoRow(icon: String, title: String, detail: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit = {}) {
    Row(modifier.fillMaxWidth().card().padding(horizontal = 15.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Text(icon, fontSize = 17.sp)
        }
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = RungsColors.cream)
            Text(detail, fontSize = 12.5.sp, color = RungsColors.muted)
        }
        trailing()
    }
}

/** The solved ladder, top rung first, each step lit (the website's answerLadderHTML). */
@Composable
fun AnswerLadder(puzzle: Puzzle, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().testTag("answer-ladder")) {
        Row(Modifier.matchParentSize()) {
            Box(Modifier.width(9.dp).fillMaxHeight().clip(RoundedCornerShape(5.dp)).background(RungsColors.rail))
            Spacer(Modifier.weight(1f))
            Box(Modifier.width(9.dp).fillMaxHeight().clip(RoundedCornerShape(5.dp)).background(RungsColors.rail))
        }
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (pi in puzzle.order.reversed()) {
                Row(Modifier.fillMaxWidth().heightIn(min = 42.dp).clip(RoundedCornerShape(11.dp))
                    .background(Brush.verticalGradient(listOf(RungsColors.good, RungsColors.goodDeep))).padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                    val runs = puzzle.phrase(pi, lit = true)
                    for ((k, r) in runs.withIndex()) {
                        if (k > 0) Spacer(Modifier.width(8.dp))
                        PhraseText(r, 16.sp, Modifier.weight(1f, fill = false))
                    }
                    puzzle.marks?.getOrNull(pi)?.let {
                        Text("  → $it", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = RungsColors.goodText, maxLines = 1)
                    }
                }
            }
        }
    }
}

/** The question that opens once all four pairs hold: what is the hidden ladder? Free. */
@Composable
fun LadderQuestionSheet(model: GameModel, onClose: () -> Unit) {
    CardOrSheet("ladder-question", onClose) {
        val g = model.game
        Column(Modifier.padding(horizontal = 22.dp).padding(bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(if (g.ladderFound) "Ladder: ${g.puzzle.stackName}" else "All four pairs hold.", fontSize = 20.sp, fontWeight = FontWeight.Bold,
                color = RungsColors.cream)
            Text(if (g.ladderFound) "Now put the lowest at the bottom and climb." else "The lit words climb a hidden ladder. What is it?",
                fontSize = 14.5.sp, color = RungsColors.muted)
            for (row in g.choiceOrder.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                for (c in row) {
                    val wrong = c in g.wrongChoices
                    val right = g.ladderFound && c == 0
                    val enabled = !wrong && !g.ladderFound
                    Box(Modifier.weight(1f).heightIn(min = 56.dp).clip(RoundedCornerShape(14.dp))
                        .background(if (right) RungsColors.gold else Color.White.copy(alpha = 0.07f))
                        .clickable(enabled = enabled) { model.guessLadder(c) }
                        .semantics { if (!enabled) disabled() }
                        .padding(horizontal = 6.dp).testTag("choice-$c"), contentAlignment = Alignment.Center) {
                        Text(g.choiceNames[c], fontSize = 15.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, maxLines = 2,
                            textDecoration = if (wrong) TextDecoration.LineThrough else null,
                            color = if (right) RungsColors.ink else RungsColors.cream.copy(alpha = if (wrong) 0.35f else 1f))
                    }
                }
            }
            Text("Guessing is free. It doesn't use a try. Naming it marks your result with 💡.", fontSize = 12.sp, color = RungsColors.muted,
                textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(top = 4.dp))
        }
    }
}

// Full screens, opened from the menu. Each has a top bar with back; the system back gesture does the same.

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Page(title: String, tag: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    NightBackground(Modifier.testTag(tag)) {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            TopAppBar(title = { Text(title) }, colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
                    }
                })
            // On a tablet the page keeps a reading width in the middle of the screen.
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                Column(Modifier.widthIn(max = 640.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp)
                    .padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
            }
        }
    }
}

@Composable
fun StatsScreen(store: Store, today: DayKey, onBack: () -> Unit) = Page("Statistics", "stats-page", onBack) {
    val s = store.stats
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${s.gamesPlayed}", "Played", Modifier.weight(1f))
        Stat("${s.winPercent}%", "Climbed", Modifier.weight(1f))
        Stat("${s.liveStreak(today)}", "Streak", Modifier.weight(1f))
        Stat("${s.maxStreak}", "Best streak", Modifier.weight(1f))
    }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("TRIES TO CLIMB", fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = RungsColors.muted)
        val most = maxOf(1, s.dist.values.maxOrNull() ?: 1)
        val mine = s.history[today.toString()]?.let { if (it.won) "${it.tries}" else "X" }
        for (k in Stats.ROWS) {
            val n = s.dist[k] ?: 0
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (k == "X") "Missed" else k, fontSize = 13.sp, color = RungsColors.cream, modifier = Modifier.width(56.dp))
                BoxWithConstraints(Modifier.weight(1f).height(20.dp)) {
                    Box(Modifier.width(maxOf(18.dp, maxWidth * (n.toFloat() / most))).fillMaxHeight().clip(RoundedCornerShape(4.dp))
                        .background(if (k == mine) RungsColors.gold else if (n > 0) RungsColors.good else Color.White.copy(alpha = 0.08f)),
                        contentAlignment = Alignment.CenterEnd) {
                        Text("$n", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (k == mine) RungsColors.ink else Color.White,
                            modifier = Modifier.padding(end = 5.dp))
                    }
                }
            }
        }
        s.averageTries?.let { Text("Average: %.1f tries".format(Locale.US, it), fontSize = 13.sp, color = RungsColors.muted) }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${s.kindsClimbed.size}/${Kind.entries.size}", "Kinds climbed", Modifier.weight(1f))
        Stat("${store.practiceStats.played}", "Practice played", Modifier.weight(1f))
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier.card().padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold, color = RungsColors.cream)
        Text(label, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = RungsColors.muted)
    }
}

@Composable
fun AboutScreen(version: String, build: String, onLink: (String) -> Unit, onBack: () -> Unit) = Page("About Rungs", "about", onBack) {
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        AboutRow("Version", version, "about-version")
        AboutRow("Build", build, "about-build")
        AboutRow("Made by", "runMast", "about-maker")
    }
    Text("When you report a problem, please include the version and build.", fontSize = 13.sp, color = RungsColors.muted)
    Column(Modifier.fillMaxWidth().card()) {
        for ((label, url, tag) in listOf(Triple("Rungs on the web", Rungs.GAME_URL, "link-web"),
            Triple("More games: Game Shelf", "https://gameshelf.co", "link-shelf"),
            Triple("Privacy", "https://gameshelf.co/privacy/", "link-privacy"))) {
            Text(label, color = RungsColors.gold, fontSize = 16.sp, modifier = Modifier.fillMaxWidth().clickable { onLink(url) }.padding(16.dp).testTag(tag))
        }
    }
    Text("Rungs keeps your games on this device. It collects nothing, and has no sign-in or ads. Leaderboards are Google Play Games.",
        fontSize = 13.sp, color = RungsColors.muted)
}

@Composable
private fun AboutRow(k: String, v: String, tag: String) {
    Row { Text(k, color = RungsColors.cream, modifier = Modifier.weight(1f)); Text(v, color = RungsColors.muted, modifier = Modifier.testTag(tag)) }
}

@Composable
fun HowToScreen(onBack: () -> Unit) = Page("How to play", "how-to", onBack) {
    for ((title, text) in listOf(
        "The goal" to "Pair the eight tiles into four pairs (most days, phrases), then stack them on the ladder from least at the bottom to most at the top. You have four tries.",
        "Pairing" to "Drag a word onto its partner, or tap two words. The pair lands on the lowest open rung. Hold a picture to see it bigger.",
        "Moving rungs" to "Drag a rung up or down to reorder it. Swipe it sideways to take it apart. Tap it to flip its two words.",
        "Climbing" to "Tap Climb to check. A cracked rung holds two words that belong with other partners. Once all four pairs hold, you'll see how many rungs are in the right place.",
        "The hidden ladder" to "One word in each phrase is a step on a ladder: PUPPY LOVE, FIFTEEN MINUTES, THIRTY SOMETHING, FORTY WINKS climb tennis scores. Some days it hides another way: the whole phrase, a scrambled word, initials, a word hidden inside, or letters across the gap.",
        "Name it, or ask" to "Once the pairs hold, you can name the ladder for free. Hold 💡 to see how today's ladder hides. Either one marks your result with 💡.",
    )) {
        Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = RungsColors.gold)
            Text(text, fontSize = 15.sp, color = RungsColors.cream)
        }
    }
}

/** The first launch: three short cards, then a hands-on practice ladder (or straight to today's). */
@Composable
fun TutorialScreen(onStart: () -> Unit, onSkip: () -> Unit) {
    var page by rememberSaveable { mutableIntStateOf(0) }
    val pages = listOf(
        Triple("Pair the words", "Eight tiles make four pairs, most days phrases. Drag a tile onto its partner, or tap two.", "🔗"),
        Triple("Climb least to most", "Stack the four pairs on the ladder, the smallest at the bottom. Tap Climb to check. Four tries.", "🪜"),
        Triple("Find the hidden ladder", "One word in each phrase is a step on a hidden ladder. Name it for free once your pairs hold.", "✨"),
    )
    NightBackground(Modifier.testTag("tutorial")) {
        // On a tablet the cards keep a phone's reading width in the middle of the screen.
        Column(Modifier.align(Alignment.Center).widthIn(max = 560.dp).fillMaxSize().systemBarsPadding().padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            Text(pages[page].third, fontSize = 60.sp)
            Text(pages[page].first, fontFamily = TitleFont, fontSize = 30.sp, fontWeight = FontWeight.Bold, color = RungsColors.cream,
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 24.dp).testTag("tutorial-title"))
            Text(pages[page].second, fontSize = 17.sp, color = RungsColors.muted, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 16.dp, start = 6.dp, end = 6.dp))
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 24.dp)) {
                pages.indices.forEach { i ->
                    Box(Modifier.height(8.dp).width(if (i == page) 22.dp else 8.dp).clip(CircleShape)
                        .background(if (i == page) RungsColors.gold else Color.White.copy(alpha = 0.2f)))
                }
            }
            val last = page == pages.size - 1
            GoldButton(if (!last) "Next" else "Try a practice ladder", Modifier.testTag("tutorial-next")) { if (!last) page++ else onStart() }
            TextButton(onClick = onSkip, modifier = Modifier.padding(top = 8.dp).testTag("tutorial-skip")) {
                Text(if (!last) "Skip" else "Skip to today's puzzle", color = RungsColors.muted)
            }
        }
    }
}

/**
 * Every earlier daily puzzle, by month, colored by how you did. Tap a day to play it as practice (the website's practice
 * calendar). Practice never touches the streak, the stats or Play Games.
 */
@Composable
fun PastClimbsScreen(store: Store, today: DayKey, onPlay: (DayKey) -> Unit, onToday: () -> Unit, onBack: () -> Unit) =
    Page("Past climbs", "past", onBack) {
        val first = PuzzleBook.shared.firstPracticeDay
        var month by rememberSaveable { mutableStateOf(DayKey(today.year, today.month, 1).toString()) }
        var picked by rememberSaveable { mutableStateOf<String?>(null) }
        val m = DayKey.parse(month)!!
        val canBack = m > DayKey(first.year, first.month, 1)
        val canForward = m < DayKey(today.year, today.month, 1)
        fun result(d: DayKey): DayResult? = store.stats.history[d.toString()] ?: store.practiceStats.history[d.toString()]
        val title = m.date.format(DateTimeFormatter.ofPattern("LLLL yyyy", Locale.US))
        Column(Modifier.fillMaxWidth().card().padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { month = m.date.minusMonths(1).let { DayKey(it.year, it.monthValue, 1) }.toString(); picked = null },
                    enabled = canBack, modifier = Modifier.testTag("past-prev")) { Text("‹", fontSize = 22.sp) }
                Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = RungsColors.cream, textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f).testTag("past-month"))
                TextButton(onClick = { month = m.date.plusMonths(1).let { DayKey(it.year, it.monthValue, 1) }.toString(); picked = null },
                    enabled = canForward, modifier = Modifier.testTag("past-next")) { Text("›", fontSize = 22.sp) }
            }
            Row { for (d in listOf("S", "M", "T", "W", "T", "F", "S")) Text(d, fontSize = 10.5.sp, fontWeight = FontWeight.Bold,
                color = RungsColors.muted, textAlign = TextAlign.Center, modifier = Modifier.weight(1f)) }
            val lead = m.date.dayOfWeek.value % 7
            val days = m.date.lengthOfMonth()
            val cells = List(lead) { null } + (1..days).map { DayKey(m.year, m.month, it) }
            for (week in cells.chunked(7)) Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                for (k in 0 until 7) {
                    val d = week.getOrNull(k)
                    if (d == null) { Spacer(Modifier.weight(1f).height(38.dp)); continue }
                    val playable = d >= first && d < today
                    val isToday = d == today
                    val r = result(d)
                    val bg = when { r == null -> Color.White.copy(alpha = if (playable) 0.05f else 0f); r.won -> RungsColors.good.copy(alpha = 0.4f); else -> RungsColors.bad.copy(alpha = 0.45f) }
                    val fg = when { r == null -> if (playable || isToday) RungsColors.cream.copy(alpha = 0.85f) else RungsColors.muted.copy(alpha = 0.35f)
                        r.won -> RungsColors.goodText; else -> RungsColors.badText }
                    Box(Modifier.weight(1f).height(38.dp).clip(RoundedCornerShape(9.dp)).background(bg)
                        .border(2.dp, if (isToday) RungsColors.gold else if (picked == d.toString()) RungsColors.cream else Color.Transparent, RoundedCornerShape(9.dp))
                        .clickable(enabled = playable || isToday) { if (playable) picked = d.toString() else onToday() }
                        .semantics { contentDescription = "$title ${d.day}" + (r?.let { if (it.won) ", climbed" else ", missed" } ?: "") }
                        .testTag("day-$d"), contentAlignment = Alignment.Center) {
                        Text("${d.day}", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = fg)
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            for ((c, t) in listOf(RungsColors.good.copy(alpha = 0.4f) to "Climbed", RungsColors.bad.copy(alpha = 0.45f) to "Missed",
                Color.White.copy(alpha = 0.05f) to "Not played")) Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(12.dp).clip(RoundedCornerShape(3.dp)).background(c))
                Text(" $t", fontSize = 12.sp, color = RungsColors.muted)
            }
        }
        picked?.let(DayKey::parse)?.let { d ->
            Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Rungs #${Schedule.number(d)} · ${d.date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.US))}",
                    fontSize = 16.sp, fontWeight = FontWeight.Bold, color = RungsColors.cream)
                result(d)?.let { Text(if (it.won) "You climbed it in ${it.tries}." else "You missed this one.", fontSize = 14.sp, color = RungsColors.muted) }
                GoldButton("Play as practice", Modifier.testTag("start-practice")) { onPlay(d) }
                Text("Practice doesn't change your streak, stats or leaderboards.", fontSize = 12.sp, color = RungsColors.muted)
            }
        }
    }

// Dialogs

@Composable
fun ReminderDialog(on: Boolean, hour: Int, minute: Int, onToggle: (Boolean) -> Unit, onTime: () -> Unit, onClose: () -> Unit) {
    AlertDialog(onDismissRequest = onClose, modifier = Modifier.testTag("reminder-dialog"),
        title = { Text("Daily reminder") },
        text = {
            Column {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("Remind me", fontSize = 16.sp, modifier = Modifier.weight(1f))
                    Switch(on, onCheckedChange = onToggle, modifier = Modifier.testTag("reminder-toggle"))
                }
                if (on) TextButton(onClick = onTime, modifier = Modifier.testTag("reminder-time")) {
                    Text("At %d:%02d %s".format(if (hour % 12 == 0) 12 else hour % 12, minute, if (hour < 12) "AM" else "PM"))
                }
                Text("Set on this device, and skipped on days you've already played. It may come a few minutes late.",
                    fontSize = 13.sp, color = RungsColors.muted, modifier = Modifier.padding(top = 8.dp))
            }
        },
        confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("reminder-done")) { Text("Done") } })
}

/** Asked once, after the first win: never at launch. */
@Composable
fun AskReminderDialog(onYes: () -> Unit, onNo: () -> Unit) {
    AlertDialog(onDismissRequest = onNo, modifier = Modifier.testTag("ask-reminder"),
        title = { Text("A reminder tomorrow?") },
        text = { Text("Rungs can remind you once a day when the new ladder is ready, only on days you haven't played.") },
        confirmButton = { TextButton(onClick = onYes, modifier = Modifier.testTag("ask-reminder-yes")) { Text("Remind me") } },
        dismissButton = { TextButton(onClick = onNo, modifier = Modifier.testTag("ask-reminder-no")) { Text("Not now") } })
}

/** The Play Games name card: once, after a finished game, only when Play Games signed in. */
@Composable
fun NameCard(name: String, onChange: () -> Unit, onKeep: () -> Unit) {
    AlertDialog(onDismissRequest = onKeep, modifier = Modifier.testTag("name-card"),
        title = { Text("Your leaderboard name") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("On Rungs' leaderboards you'll appear as $name.")
                Text("This is your Google Play Games name. You can change it in Play Games.", fontSize = 13.sp, color = RungsColors.muted)
            }
        },
        confirmButton = { TextButton(onClick = onKeep, modifier = Modifier.testTag("name-keep")) { Text("Keep it") } },
        dismissButton = { TextButton(onClick = onChange, modifier = Modifier.testTag("name-change")) { Text("Change name") } })
}
