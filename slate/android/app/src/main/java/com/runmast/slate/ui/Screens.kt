package com.runmast.slate.ui

import androidx.compose.foundation.background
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Mode
import com.runmast.slate.engine.Rating
import com.runmast.slate.engine.Slate
import com.runmast.slate.engine.Stats

// The results sheet (mock-up 2)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FinishSheet(model: GameModel, reminderOn: Boolean, onReminder: (Boolean) -> Unit, onShare: () -> Unit, onStats: () -> Unit,
                onTrophy: () -> Unit, onClose: () -> Unit) {
    if (LocalWide.current) {
        // A tablet: a card in the middle of the screen, not a sheet stretched along the bottom.
        val maxH = (LocalConfiguration.current.screenHeightDp * 0.9f).dp
        Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(Modifier.widthIn(max = 520.dp).fillMaxWidth(0.9f).heightIn(max = maxH).clip(RoundedCornerShape(28.dp))
                .background(SlateColors.sheet).padding(top = 22.dp).testTag("finish")) {
                FinishContent(model, reminderOn, onReminder, onShare, onStats, onTrophy, onClose)
            }
        }
        return
    }
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = state, containerColor = SlateColors.sheet,
        modifier = Modifier.testTag("finish")) {
        FinishContent(model, reminderOn, onReminder, onShare, onStats, onTrophy, onClose)
    }
}

@Composable
private fun FinishContent(model: GameModel, reminderOn: Boolean, onReminder: (Boolean) -> Unit, onShare: () -> Unit, onStats: () -> Unit,
                          onTrophy: () -> Unit, onClose: () -> Unit) {
    run {
        val game = model.game
        val stats = model.store.stats
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 22.dp).padding(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Text("SLATE #${game.puzzleNumber} · ${if (game.won) "ALL 8 SOLVED" else "${game.wordsCompleted} OF 8"}",
                fontSize = 14.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = SlateColors.muted)
            MiniGrid(game, 15.dp, Modifier.rotate(-2f).padding(vertical = 12.dp))
            Text(if (game.won) "${game.score}" else "✗", fontSize = 64.sp, fontWeight = FontWeight.Black,
                color = if (game.won) SlateColors.chalk else SlateColors.bad)
            val r = game.rating
            if (r != null) {
                Text("${r.emoji}  ${r.name}", fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 2.sp, color = SlateColors.gold)
                Text(Rating.messages[r.key] ?: "", fontSize = 14.sp, color = SlateColors.muted, textAlign = TextAlign.Center)
            } else {
                Text(game.lossReason ?: "", fontSize = 14.sp, color = SlateColors.muted, textAlign = TextAlign.Center)
            }
            Text("FINAL SCORE · LOWER IS BETTER", fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp,
                color = SlateColors.muted, modifier = Modifier.padding(top = 10.dp))

            Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (game.practice) {
                    InfoRow("🕘", "Practice game", "Doesn't change your stats or streak")
                } else {
                    val s = model.standing
                    InfoRow("🏆", "Today's leaderboard",
                        if (s != null) "Google Play Games · ${s.players} players" else "Play Games: tap to see where you placed",
                        trailing = { if (s != null) Text("Top ${s.topPercent}%", color = SlateColors.good, fontWeight = FontWeight.Bold) },
                        modifier = Modifier.clickable(onClick = onTrophy).testTag("finish-leaderboard"))
                    val n = stats.currentStreak
                    val best = stats.maxStreak
                    InfoRow("🔥", if (n == 0) "No streak right now" else if (n == 1) "1-day streak" else "$n-day streak",
                        if (n == 0) (if (best > 0) "Best: $best ${if (best == 1) "day" else "days"}. Solve tomorrow's to start again." else "Solve tomorrow's to start one.")
                        else "Best: $best ${if (best == 1) "day" else "days"}",
                        modifier = Modifier.clickable(onClick = onStats).testTag("finish-streak"))
                    InfoRow("📚", if (model.savedForShelf) "Saved for Game Shelf" else "Not saved for Game Shelf",
                        if (model.savedForShelf) "Game Shelf reads it from here, no copying or pasting" else "Slate couldn't save it on this phone",
                        trailing = { Text(if (model.savedForShelf) "✓" else "!", color = if (model.savedForShelf) SlateColors.good else SlateColors.gold, fontWeight = FontWeight.Bold) })
                    InfoRow("⏰", "Remind me tomorrow", "Only if you haven't played yet",
                        trailing = { Switch(reminderOn, onCheckedChange = onReminder, modifier = Modifier.testTag("reminder-switch")) })
                }
            }
            GoldButton("Share result", Modifier.padding(top = 16.dp).testTag("share"), onShare)
            TextButton(onClick = onClose, modifier = Modifier.padding(top = 4.dp).testTag("close-finish")) {
                Text("Back to the board", color = SlateColors.muted, fontSize = 16.sp)
            }
            if (!game.practice) Countdown()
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
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = SlateColors.chalk)
            Text(detail, fontSize = 12.5.sp, color = SlateColors.muted)
        }
        trailing()
    }
}

/** The finished grid as colored squares, with no letters (nothing to spoil). */
@Composable
fun MiniGrid(game: Game, cell: Dp, modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(cell * 0.2f)) {
        for (r in 0 until Slate.WORD_COUNT) Row(horizontalArrangement = Arrangement.spacedBy(cell * 0.2f)) {
            for (c in 0 until Slate.WORD_LENGTH) {
                val color = if (!game.isSolved(r) && game.over) SlateColors.bad.copy(alpha = 0.7f)
                    else if (Slate.isVowel(game.answer(r)[c])) SlateColors.sageDeep else SlateColors.tile
                Box(Modifier.size(cell).clip(RoundedCornerShape(cell * 0.25f)).background(color))
            }
        }
    }
}

// Full screens, opened from the menu. Each has a top bar with back; the system back gesture does the same.

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Page(title: String, tag: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    SlateBackground(Modifier.testTag(tag)) {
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
fun StatsScreen(stats: Stats, onBack: () -> Unit) = Page("Statistics", "stats-page", onBack) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${stats.gamesPlayed}", "Played", Modifier.weight(1f))
        Stat("${stats.winPercent}%", "Solved", Modifier.weight(1f))
        Stat("${stats.liveStreak()}", "Streak", Modifier.weight(1f))
        Stat("${stats.maxStreak}", "Best streak", Modifier.weight(1f))
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat(stats.bestScore?.toString() ?: "–", "Best score", Modifier.weight(1f))
        Stat(stats.averageScore?.let { "%.1f".format(it) } ?: "–", "Average", Modifier.weight(1f))
    }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("RATINGS", fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = SlateColors.muted)
        val most = maxOf(1, stats.ratingDistribution.values.maxOrNull() ?: 1)
        for (k in Rating.keys) {
            val n = stats.ratingDistribution[k] ?: 0
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(k, fontSize = 13.sp, color = SlateColors.chalk, modifier = Modifier.width(92.dp))
                BoxWithConstraints(Modifier.weight(1f).height(20.dp)) {
                    Box(Modifier.width(maxOf(18.dp, maxWidth * (n.toFloat() / most))).fillMaxHeight().clip(RoundedCornerShape(4.dp))
                        .background(if (n > 0) SlateColors.sage else Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.CenterEnd) {
                        Text("$n", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White, modifier = Modifier.padding(end = 5.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier.card().padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold, color = SlateColors.chalk)
        Text(label, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = SlateColors.muted)
    }
}

@Composable
fun AboutScreen(version: String, build: String, onLink: (String) -> Unit, onBack: () -> Unit) = Page("About Slate", "about", onBack) {
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        AboutRow("Version", version, "about-version")
        AboutRow("Build", build, "about-build")
        AboutRow("Made by", "runMast", "about-maker")
    }
    Text("When you report a problem, please include the version and build.", fontSize = 13.sp, color = SlateColors.muted)
    Column(Modifier.fillMaxWidth().card(), verticalArrangement = Arrangement.spacedBy(0.dp)) {
        for ((label, url, tag) in listOf(Triple("Slate on the web", Slate.GAME_URL, "link-web"),
            Triple("More games: Game Shelf", "https://gameshelf.co", "link-shelf"),
            Triple("Privacy", "https://gameshelf.co/privacy/", "link-privacy"))) {
            Text(label, color = SlateColors.gold, fontSize = 16.sp, modifier = Modifier.fillMaxWidth().clickable { onLink(url) }
                .padding(16.dp).testTag(tag))
        }
    }
    Text("Slate keeps your games on this phone. It collects nothing, and has no sign-in or ads. Leaderboards are Google Play Games.",
        fontSize = 13.sp, color = SlateColors.muted)
}

@Composable
private fun AboutRow(k: String, v: String, tag: String) {
    Row { Text(k, color = SlateColors.chalk, modifier = Modifier.weight(1f)); Text(v, color = SlateColors.muted, modifier = Modifier.testTag(tag)) }
}

@Composable
fun RulesScreen(onBack: () -> Unit) = Page("All the rules", "rules", onBack) {
    for ((title, text) in listOf(
        "The goal" to "Find all 8 five-letter words. The vowels are filled in. Lower score is better.",
        "Guessing" to "Tap a square, then a letter. Tap a letter you placed to erase it. When a word is full, it's checked. A made-up word just clears, at no cost. A real word that's wrong adds 1 point (below).",
        "What adds points" to "A real word that's wrong, or a letter clue (hold a letter until the gold ring fills, and it shows in every word). Each one adds 1 point to every word you haven't solved yet. Word Cost, at the top, shows what the next word you solve will add.",
        "Solve early" to "Words you solve before any mistakes or clues score 0.",
        "Easy mode" to "Solve a word and its letters show up in the other words for free. Hard mode doesn't do that.",
        "The limit" to "The game ends at 50 points, or as soon as you can't finish under 50.",
    )) {
        Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = SlateColors.gold)
            Text(text, fontSize = 15.sp, color = SlateColors.chalk)
        }
    }
}

/** The four intro cards. On first launch they fill the screen (with Skip); from the menu they replay, with a link to all the rules. */
@Composable
fun TutorialScreen(replay: Boolean, onRules: () -> Unit, onDone: () -> Unit) {
    var page by rememberSaveable { mutableIntStateOf(0) }
    val pages = listOf(
        Triple("Find 8 words", "Eight five-letter words, the same for everyone today. The vowels are filled in for you.", "🔠"),
        Triple("Lower score wins", "A wrong word or a letter clue adds 1 point to every word you haven't solved yet. So solve words early.", "⬇️"),
        Triple("Tap to guess, hold for a clue", "Tap a square, then a letter. Tap it again to erase. A made-up word costs nothing. Hold a letter to show it in every word: that's a clue.", "👆"),
        Triple("Easy mode helps", "Solve a word and its letters show up in the other words for free. Hard mode doesn't do that.", "✨"),
    )
    SlateBackground(Modifier.testTag("tutorial")) {
        // On a tablet the cards keep a phone's reading width in the middle of the screen.
        Column(Modifier.align(Alignment.Center).widthIn(max = 560.dp).fillMaxSize().systemBarsPadding().padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            Text(pages[page].third, fontSize = 60.sp)
            Text(pages[page].first, fontSize = 28.sp, fontWeight = FontWeight.ExtraBold, color = SlateColors.chalk, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 24.dp).testTag("tutorial-title"))
            Text(pages[page].second, fontSize = 17.sp, color = SlateColors.muted, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 16.dp, start = 6.dp, end = 6.dp))
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 24.dp)) {
                pages.indices.forEach { i ->
                    Box(Modifier.height(8.dp).width(if (i == page) 22.dp else 8.dp).clip(CircleShape)
                        .background(if (i == page) SlateColors.gold else Color.White.copy(alpha = 0.2f)))
                }
            }
            val last = page == pages.size - 1
            GoldButton(if (!last) "Next" else if (replay) "Got it" else "Let's play", Modifier.testTag("tutorial-next")) {
                if (!last) page++ else onDone()
            }
            TextButton(onClick = if (replay) onRules else onDone, modifier = Modifier.padding(top = 8.dp).testTag(if (replay) "tutorial-rules" else "tutorial-skip")) {
                Text(if (replay) "All the rules" else "Skip", color = SlateColors.muted)
            }
        }
    }
}

// Dialogs

@Composable
fun ModeDialog(current: Mode, gameStarted: Boolean, gameMode: Mode, onPick: (Mode) -> Unit, onClose: () -> Unit) {
    AlertDialog(onDismissRequest = onClose, modifier = Modifier.testTag("mode-dialog"),
        title = { Text("Easy or Hard") },
        text = {
            Column {
                for (m in Mode.entries) Row(Modifier.fillMaxWidth().clickable { onPick(m) }.testTag("mode-${m.name}").padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(selected = current == m, onClick = { onPick(m) })
                    Text(m.label, fontSize = 16.sp)
                }
                Text(if (gameStarted) "Today's game keeps ${gameMode.label}. A change starts with your next game."
                     else "Easy: a solved word's consonants appear free in the other words. Hard: they don't, so every consonant counts.",
                    fontSize = 13.sp, color = SlateColors.muted, modifier = Modifier.padding(top = 8.dp))
            }
        },
        confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("mode-done")) { Text("Done") } })
}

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
                Text("Set on your phone, and skipped on days you've already played. It may come a few minutes late.",
                    fontSize = 13.sp, color = SlateColors.muted, modifier = Modifier.padding(top = 8.dp))
            }
        },
        confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("reminder-done")) { Text("Done") } })
}

/** Asked once, after the first win (decision 4): never at launch. */
@Composable
fun AskReminderDialog(onYes: () -> Unit, onNo: () -> Unit) {
    AlertDialog(onDismissRequest = onNo, modifier = Modifier.testTag("ask-reminder"),
        title = { Text("A reminder tomorrow?") },
        text = { Text("Slate can remind you once a day when the new puzzle is ready, only on days you haven't played.") },
        confirmButton = { TextButton(onClick = onYes, modifier = Modifier.testTag("ask-reminder-yes")) { Text("Remind me") } },
        dismissButton = { TextButton(onClick = onNo, modifier = Modifier.testTag("ask-reminder-no")) { Text("Not now") } })
}

/** The Play Games name card (decision 3, mock-up 3): once, after a finished game, only when Play Games signed in. */
@Composable
fun NameCard(name: String, onChange: () -> Unit, onKeep: () -> Unit) {
    AlertDialog(onDismissRequest = onKeep, modifier = Modifier.testTag("name-card"),
        title = { Text("Your leaderboard name") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("On Slate's leaderboards you'll appear as $name.")
                Text("This is your Google Play Games name. You can change it in Play Games.", fontSize = 13.sp, color = SlateColors.muted)
            }
        },
        confirmButton = { TextButton(onClick = onKeep, modifier = Modifier.testTag("name-keep")) { Text("Keep it") } },
        dismissButton = { TextButton(onClick = onChange, modifier = Modifier.testTag("name-change")) { Text("Change name") } })
}
