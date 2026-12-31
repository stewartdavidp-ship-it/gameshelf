package com.runmast.parity.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.runmast.parity.engine.Game
import com.runmast.parity.engine.Kind
import com.runmast.parity.engine.Level
import com.runmast.parity.engine.Parity
import com.runmast.parity.engine.Stats
import com.runmast.parity.engine.Suggestion
import com.runmast.parity.engine.Tables

// The result sheet (mock-up 3)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FinishSheet(model: GameModel, reminderOn: Boolean, reminderTime: String, onReminder: (Boolean) -> Unit, onShare: () -> Unit,
                onLeaderboards: () -> Unit, onClose: () -> Unit) {
    if (LocalWide.current) {
        // A tablet: a card in the middle of the screen, not a sheet stretched along the bottom.
        val maxH = (LocalConfiguration.current.screenHeightDp * 0.9f).dp
        Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(Modifier.widthIn(max = 520.dp).fillMaxWidth(0.9f).heightIn(max = maxH).clip(RoundedCornerShape(28.dp))
                .background(PColors.sheet).padding(top = 22.dp).testTag("finish")) {
                FinishContent(model, reminderOn, reminderTime, onReminder, onShare, onLeaderboards, onClose)
            }
        }
        return
    }
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = state, containerColor = PColors.sheet, modifier = Modifier.testTag("finish")) {
        FinishContent(model, reminderOn, reminderTime, onReminder, onShare, onLeaderboards, onClose)
    }
}

@Composable
private fun FinishContent(model: GameModel, reminderOn: Boolean, reminderTime: String, onReminder: (Boolean) -> Unit, onShare: () -> Unit,
                          onLeaderboards: () -> Unit, onClose: () -> Unit) {
    val g = model.game ?: return
    val stats = model.store.stats
    run {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(eyebrow(g), style = label(12.sp), letterSpacing = 1.4.sp, color = PColors.muted)
            Text(g.headline, style = numeral(48.sp), color = if (g.won) PColors.ok else PColors.accent, modifier = Modifier.testTag("headline"))
            Text(detail(g, stats), fontSize = 17.sp, color = PColors.muted)
            Column(Modifier.fillMaxWidth().panel().padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("YOUR PATH HOME", style = label(11.sp), letterSpacing = 1.sp, color = PColors.muted)
                PathChart(g.path, g.moves, g.par, Modifier.fillMaxWidth().height(90.dp), color = if (g.won) PColors.ok else PColors.accent, showCursor = false)
            }
            Distribution(stats, g.distRow)
            model.suggestion?.let { SuggestionBox(model, it) }
            if (g.kind.isDaily) {
                Column(Modifier.fillMaxWidth().panel()) {
                    // Only once Play Games is set up for Parity: until then the row would lead nowhere.
                    if (model.playGames.configured) {
                        val s = model.standing
                        InfoRow("🏆", "Today’s leaderboard",
                            if (s != null) "Google Play Games, today" else "Google Play Games: tap to see where you placed",
                            Modifier.clickable(onClick = onLeaderboards).testTag("finish-leaderboard")) {
                            if (s != null) Text("#${s.rank} of ${s.players}", fontWeight = FontWeight.Bold, color = PColors.ok)
                        }
                        HorizontalDivider(color = PColors.line)
                    }
                    val n = stats.liveStreak(model.today)
                    InfoRow("🔥", if (n <= 1) (if (n == 1) "1-day streak" else "No streak right now") else "$n-day streak",
                        "Best: ${stats.maxStreak} ${if (stats.maxStreak == 1) "day" else "days"}")
                    HorizontalDivider(color = PColors.line)
                    InfoRow("📚", if (model.savedForShelf) "Saved for Game Shelf" else "Not saved for Game Shelf",
                        if (model.savedForShelf) "Game Shelf reads it from here, no copying or pasting"
                        else if (g.won) "Parity couldn't save it on this device" else "Only solved boards go to Game Shelf",
                        Modifier.testTag("finish-shelf")) {
                        Text(if (model.savedForShelf) "✓" else "–", fontWeight = FontWeight.Bold, color = if (model.savedForShelf) PColors.ok else PColors.muted)
                    }
                    HorizontalDivider(color = PColors.line)
                    InfoRow("⏰", "Remind me tomorrow", "$reminderTime, only if you haven't played") {
                        Switch(reminderOn, onCheckedChange = onReminder, modifier = Modifier.testTag("reminder-switch"))
                    }
                }
            }
            if (g.kind.isDaily && g.won) BigButton("Share result", Modifier.testTag("share"), primary = true, onClick = onShare)
            if (!g.kind.isDaily && !model.todayInfo.done) BigButton("Play today’s puzzle #${model.todayInfo.number}", Modifier.testTag("finish-today")) { model.playToday() }
            if (model.suggestion == null) BigButton(model.nextBoardLabel, Modifier.testTag("finish-next"), primary = !(g.kind.isDaily && g.won)) { model.nextBoard() }
            TextButton(onClick = onClose, modifier = Modifier.fillMaxWidth().testTag("close-finish")) {
                Text("Back to the board", color = PColors.muted, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

private fun eyebrow(g: Game) = when (g.kind) {
    is Kind.Daily -> "PARITY #${g.puzzleNumber ?: 0} · ${g.rules.label.uppercase()}"
    is Kind.Starter -> "STARTER"
    Kind.Free -> "FREE BOARD · ${g.rules.label.uppercase()}"
    is Kind.Lesson -> "LESSON"
}

private fun detail(g: Game, stats: Stats): String {
    if (g.shown) return "The shortest line from where you were was played for you. Par was ${g.par}."
    var s = "${g.moves} moves against a par of ${g.par}"
    s += if (g.overPar == 0) ": the shortest line there is." else ", ${g.overPar} more than the best possible."
    if (g.kind.isStarter && stats.starterStep < Level.starterLadder.size) s += " Next up: ${Level.starterLadder[stats.starterStep]} moves."
    return s
}

@Composable
private fun Distribution(stats: Stats, today: String) {
    val d = stats.dist
    val rows = Stats.distRows.filter { it.first != "shown" || (d["shown"] ?: 0) > 0 || today == "shown" }
    val most = maxOf(1, rows.maxOf { d[it.first] ?: 0 })
    Column(Modifier.fillMaxWidth().panel().padding(14.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Text("EVERY BOARD YOU’VE FINISHED", style = label(11.sp), letterSpacing = 1.sp, color = PColors.muted)
        for ((key, name) in rows) {
            val n = d[key] ?: 0; val on = key == today
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(name, style = label(11.sp), color = PColors.muted, textAlign = TextAlign.End, modifier = Modifier.width(78.dp))
                BoxWithConstraints(Modifier.weight(1f).height(16.dp)) {
                    if (n > 0) Box(Modifier.fillMaxHeight().width(maxOf(20.dp, maxWidth * (n.toFloat() / most))).clip(RoundedCornerShape(3.dp))
                        .background(if (on) (if (key == "shown") PColors.accent else PColors.ok) else Color.White.copy(alpha = 0.12f)),
                        contentAlignment = Alignment.CenterEnd) {
                        Text("$n", style = label(11.sp), color = if (on) PColors.bgDeep else PColors.ink, modifier = Modifier.padding(end = 5.dp))
                    }
                }
                Text(if (on) "◀ this one" else "", style = label(10.sp), color = PColors.muted, modifier = Modifier.width(66.dp))
            }
        }
    }
}

@Composable
private fun SuggestionBox(model: GameModel, s: Suggestion) {
    Column(Modifier.fillMaxWidth().panel().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(s.text, fontSize = 16.sp, color = PColors.ink)
        BigRow {
            BigButton(s.yes, Modifier.weight(1f).testTag("suggest-yes"), primary = true) { model.acceptSuggestion() }
            BigButton(s.no, Modifier.weight(1f).testTag("suggest-no")) { model.declineSuggestion() }
        }
    }
}

@Composable
private fun InfoRow(icon: String, title: String, detail: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit = {}) {
    Row(modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Text(icon, fontSize = 16.sp)
        }
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = PColors.ink)
            Text(detail, fontSize = 12.5.sp, color = PColors.muted)
        }
        trailing()
    }
}

// Full screens, opened from the menu. Each has a top bar with back; the system back gesture does the same.

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Page(title: String, tag: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    ParityBackground(Modifier.testTag(tag)) {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            TopAppBar(title = { Text(title) }, colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("back")) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") }
                })
            // On a tablet the page keeps a reading width in the middle of the screen.
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                Column(Modifier.widthIn(max = 640.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(bottom = 24.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
            }
        }
    }
}

@Composable
private fun SectionTitle(text: String) = Text(text.uppercase(), style = label(11.sp), letterSpacing = 1.sp, color = PColors.muted, modifier = Modifier.padding(top = 4.dp))

@Composable
private fun Footnote(text: String) = Text(text, fontSize = 13.sp, color = PColors.muted)

@Composable
private fun MenuRow(text: String, tag: String, modifier: Modifier = Modifier, checked: Boolean? = null, trailing: @Composable () -> Unit = {},
                    onClick: () -> Unit) {
    // A row with a switch says it's a switch and whether it's on (TalkBack reads it); any other row is a button.
    val act = if (checked != null) Modifier.toggleable(value = checked, role = Role.Switch, onValueChange = { onClick() })
              else Modifier.clickable(onClick = onClick).semantics { role = Role.Button }
    Row(modifier.fillMaxWidth().then(act).testTag(tag).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(text, fontSize = 16.sp, color = PColors.ink, modifier = Modifier.weight(1f))
        trailing()
    }
}

/** The menu (the iPhone app's MenuView): level, what to play, help, settings, about. */
@Composable
fun MenuPage(model: GameModel, hapticsOn: Boolean, reminderOn: Boolean, reminderTime: String, notice: String, onHaptics: (Boolean) -> Unit,
             onReminder: (Boolean) -> Unit, onReminderTime: () -> Unit, onHowTo: () -> Unit, onStats: () -> Unit, onAbout: () -> Unit,
             onLeaderboards: () -> Unit, onAchievements: () -> Unit, onBack: () -> Unit) = Page("Menu", "menu-page", onBack) {
    SectionTitle("Level")
    Row(Modifier.fillMaxWidth().panel(14.dp).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        for (l in Level.entries) {
            val on = model.level == l
            Box(Modifier.weight(1f).heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp)).background(if (on) PColors.ok else Color.Transparent)
                .clickable { model.switchLevel(l) }.semantics { role = Role.Tab; contentDescription = l.label + if (on) ", selected" else "" }
                .testTag("level-${l.name}"), contentAlignment = Alignment.Center) {
                Text(l.label, fontWeight = FontWeight.SemiBold, color = if (on) PColors.bgDeep else PColors.ink)
            }
        }
    }
    Footnote(when (model.level) {
        Level.starter -> "Starter: the Easy rules on short boards, ${Level.starterLadder.joinToString(", ")} moves, one step up per win."
        Level.easy -> "Easy: the 5 can jump to the center from anywhere. The daily board runs from 10 moves on Monday to 26 on Sunday."
        Level.hard -> "Hard: no 5 power. The daily board runs from 24 moves on Monday to 52 on Sunday."
    })

    SectionTitle("Play")
    var target by remember { mutableIntStateOf(model.store.freeTarget) }
    val longest = Tables.get(model.level.rules).maxDist
    Column(Modifier.fillMaxWidth().panel()) {
        MenuRow("📅  Today’s board", "play-daily") { model.newDaily(); onBack() }
        HorizontalDivider(color = PColors.line)
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Shortest solution", fontSize = 16.sp, color = PColors.ink, modifier = Modifier.weight(1f))
            fun set(n: Int) { target = n.coerceIn(3, longest); model.store.freeTarget = target }
            OutlinedButton(onClick = { set(target - 1) }, modifier = Modifier.size(44.dp).testTag("free-less"), contentPadding = PaddingValues(0.dp)) { Text("−", fontSize = 20.sp) }
            Text("${target.coerceAtMost(longest)} moves", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = PColors.ink,
                textAlign = TextAlign.Center, modifier = Modifier.width(92.dp).testTag("free-length"))
            OutlinedButton(onClick = { set(target + 1) }, modifier = Modifier.size(44.dp).testTag("free-more"), contentPadding = PaddingValues(0.dp)) { Text("+", fontSize = 20.sp) }
        }
        HorizontalDivider(color = PColors.line)
        MenuRow("🔀  New free board, ${target.coerceAtMost(longest)} moves", "play-free") { model.newFree(); onBack() }
    }
    Footnote("Free boards don’t change your streak or the leaderboards.")

    SectionTitle("Help and records")
    Column(Modifier.fillMaxWidth().panel()) {
        MenuRow("How to play", "menu-how", onClick = onHowTo)
        HorizontalDivider(color = PColors.line)
        MenuRow("Statistics", "menu-stats", onClick = onStats)
        HorizontalDivider(color = PColors.line)
        MenuRow("Leaderboards", "menu-leaderboards", onClick = onLeaderboards)
        HorizontalDivider(color = PColors.line)
        MenuRow("Achievements", "menu-achievements", onClick = onAchievements)
    }
    if (notice.isNotEmpty()) Text(notice, fontSize = 14.sp, color = PColors.accent, modifier = Modifier.testTag("menu-notice"))

    SectionTitle("Settings")
    Column(Modifier.fillMaxWidth().panel()) {
        MenuRow("Vibration", "haptics-toggle", checked = hapticsOn, trailing = { Switch(hapticsOn, onCheckedChange = null) }) { onHaptics(!hapticsOn) }
        HorizontalDivider(color = PColors.line)
        MenuRow("Daily reminder", "menu-reminder", checked = reminderOn, trailing = { Switch(reminderOn, onCheckedChange = null) }) { onReminder(!reminderOn) }
        if (reminderOn) {
            HorizontalDivider(color = PColors.line)
            MenuRow("Time", "reminder-time", trailing = { Text(reminderTime, color = PColors.ok, fontWeight = FontWeight.SemiBold) }, onClick = onReminderTime)
        }
    }
    Footnote("Vibration includes a crisp tick when a move takes you closer to home and a flat one when it takes you further. The reminder is set on this device and skipped on days you’ve played; it may come a few minutes late.")

    Column(Modifier.fillMaxWidth().panel()) { MenuRow("About Parity", "menu-about", onClick = onAbout) }
}

@Composable
fun StatsPage(stats: Stats, today: com.runmast.parity.engine.DayKey, onBack: () -> Unit) = Page("Statistics", "stats-page", onBack) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${stats.played}", "Played", Modifier.weight(1f)); Stat("${stats.solved}", "Solved", Modifier.weight(1f)); Stat("${stats.perfect}", "Perfect", Modifier.weight(1f))
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${stats.liveStreak(today)}", "Streak", Modifier.weight(1f)); Stat("${stats.maxStreak}", "Best streak", Modifier.weight(1f))
        Stat(if (stats.starterDone) "Done" else "${stats.starterStep} of ${Level.starterLadder.size}", "Starter", Modifier.weight(1f))
    }
    Column(Modifier.fillMaxWidth().panel().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("FINISHED BOARDS", style = label(11.sp), letterSpacing = 1.sp, color = PColors.muted)
        val most = maxOf(1, stats.dist.values.maxOrNull() ?: 1)
        for ((key, name) in Stats.distRows) {
            val n = stats.dist[key] ?: 0
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(name, style = label(12.sp), color = PColors.ink, modifier = Modifier.width(90.dp))
                BoxWithConstraints(Modifier.weight(1f).height(20.dp)) {
                    Box(Modifier.width(maxOf(20.dp, maxWidth * (n.toFloat() / most))).fillMaxHeight().clip(RoundedCornerShape(4.dp))
                        .background(if (n > 0) (if (key == "shown") PColors.accent else PColors.ok) else Color.White.copy(alpha = 0.08f)),
                        contentAlignment = Alignment.CenterEnd) {
                        Text("$n", style = label(11.sp), color = if (n > 0) PColors.bgDeep else PColors.muted, modifier = Modifier.padding(end = 5.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier.panel(14.dp).padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = numeral(26.sp), color = PColors.ink)
        Text(label, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = PColors.muted)
    }
}

@Composable
fun AboutPage(version: String, build: String, onLink: (String) -> Unit, onBack: () -> Unit) = Page("About Parity", "about", onBack) {
    Column(Modifier.fillMaxWidth().panel().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        AboutRow("Version", version, "about-version"); AboutRow("Build", build, "about-build"); AboutRow("Made by", "runMast", "about-maker")
    }
    Footnote("When you report a problem, please include the version and build.")
    Column(Modifier.fillMaxWidth().panel()) {
        for ((text, url, tag) in listOf(Triple("Parity on the web", Parity.GAME_URL, "link-web"),
            Triple("More games: Game Shelf", "https://gameshelf.co", "link-shelf"), Triple("Privacy", "https://gameshelf.co/privacy/", "link-privacy"))) {
            Text(text, color = PColors.ok, fontSize = 16.sp, modifier = Modifier.fillMaxWidth().clickable { onLink(url) }.padding(16.dp).testTag(tag))
        }
    }
    Footnote("Parity keeps your games on this device. It collects nothing, and has no sign-in or ads. Leaderboards are Google Play Games.")
}

@Composable
private fun AboutRow(k: String, v: String, tag: String) {
    Row { Text(k, color = PColors.ink, modifier = Modifier.weight(1f)); Text(v, color = PColors.muted, modifier = Modifier.testTag(tag)) }
}

@Composable
fun HowToPage(onLessons: () -> Unit, onBack: () -> Unit) = Page("How to play", "how-page", onBack) {
    HowSection("The goal", "Put the nine tiles in order, 1 2 3 / 4 5 6 / 7 8 9, in as few moves as you can. Par is the fewest possible.")
    HowRule("Odd", "1, 3, 5, 7, 9 move sideways", "Swap with the tile left or right of it, if the two differ by exactly 1.")
    HowRule("Even", "2, 4, 6, 8 move up and down", "Swap with the tile above or below it, if the two differ by exactly 1.")
    HowRule("Sum 10", "Partners trade from anywhere", "1 and 9, 2 and 8, 3 and 7, 4 and 6 swap across the whole board. They share a color.")
    HowRule("Easy", "The 5 jumps to the center", "From anywhere, trading with whatever is there. Starter and Easy only.")
    HowSection("Moves from home", "The big number is the fewest moves left from where you stand. Your path shows it after every move; drag back along it to undo.")
    HowSection("Don’t count tiles in place", "Five of nine home can still be 30 moves out. Sum-10 trades reach across the board and pull rows apart. Moves from home is the only honest score.")
    HowSection("Watch the 5", "It has no partner and only steps sideways itself, so it changes rows only when a 4 or 6 moves it. Easy hands you that jump.")
    BigButton("Play the lessons again", Modifier.testTag("play-lessons"), primary = true, onClick = onLessons)
}

@Composable
private fun HowSection(title: String, text: String) {
    Column(Modifier.fillMaxWidth().panel().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = PColors.ok)
        Text(text, fontSize = 15.sp, color = PColors.ink)
    }
}

@Composable
private fun HowRule(tag: String, title: String, text: String) {
    Row(Modifier.fillMaxWidth().panel().padding(14.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.width(70.dp)) {
            Text(tag.uppercase(), style = label(10.sp), color = PColors.accent,
                modifier = Modifier.border(1.dp, PColors.accent, RoundedCornerShape(5.dp)).padding(horizontal = 6.dp, vertical = 3.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = PColors.ink)
            Text(text, fontSize = 14.5.sp, color = PColors.muted)
        }
    }
}

// Dialogs

/** Asked once, after the first daily solve: never at launch. */
@Composable
fun AskReminderDialog(onYes: () -> Unit, onNo: () -> Unit) {
    AlertDialog(onDismissRequest = onNo, modifier = Modifier.testTag("ask-reminder"),
        title = { Text("A reminder tomorrow?") },
        text = { Text("Parity can remind you once a day when the new board is ready, only on days you haven't played.") },
        confirmButton = { TextButton(onClick = onYes, modifier = Modifier.testTag("ask-reminder-yes")) { Text("Remind me") } },
        dismissButton = { TextButton(onClick = onNo, modifier = Modifier.testTag("ask-reminder-no")) { Text("Not now") } })
}

/** The Play Games name card: once, after a finished board, only when Play Games signed in (Slate's decision 3). */
@Composable
fun NameCard(name: String, onChange: () -> Unit, onKeep: () -> Unit) {
    AlertDialog(onDismissRequest = onKeep, modifier = Modifier.testTag("name-card"),
        title = { Text("Your leaderboard name") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("On Parity's leaderboards you'll appear as $name.")
                Text("This is your Google Play Games name. You can change it in Play Games.", fontSize = 13.sp, color = PColors.muted)
            }
        },
        confirmButton = { TextButton(onClick = onKeep, modifier = Modifier.testTag("name-keep")) { Text("Keep it") } },
        dismissButton = { TextButton(onClick = onChange, modifier = Modifier.testTag("name-change")) { Text("Change name") } })
}
