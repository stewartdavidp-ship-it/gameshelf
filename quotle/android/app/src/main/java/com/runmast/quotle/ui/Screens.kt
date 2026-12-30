package com.runmast.quotle.ui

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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.engine.PracticeStats
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.engine.Stats

// Full screens, opened from the menu. Each has a top bar with back; the system back gesture does the same.

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Page(title: String, tag: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    RoomBackground(Modifier.testTag(tag)) {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            TopAppBar(title = { Text(title, style = Q.serif(20.sp), color = Q.gold) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Q.text)
                    }
                })
            // On a tablet the page keeps a reading width in the middle of the screen, and the whole width still scrolls it.
            Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), contentAlignment = Alignment.TopCenter) {
                Column(Modifier.widthIn(max = 640.dp).fillMaxWidth().padding(horizontal = 18.dp).padding(bottom = 24.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
            }
        }
    }
}

@Composable
fun StatsScreen(stats: Stats, quills: Int, practice: PracticeStats, onBack: () -> Unit) = Page("Statistics", "stats-page", onBack) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("${stats.gamesPlayed}", "Played", Modifier.weight(1f))
        Stat("${stats.winPercent}%", "Won", Modifier.weight(1f))
        Stat("${stats.liveStreak()}", "Streak", Modifier.weight(1f))
        Stat("${stats.maxStreak}", "Best streak", Modifier.weight(1f))
    }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("WINS BY TRIES", fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = Q.muted)
        val most = maxOf(1, stats.guessDistribution.values.maxOrNull() ?: 1)
        val today = stats.history[DayKey.today().toString()]
        for (k in 1..Quotle.TRIES) {
            val n = stats.guessDistribution["$k"] ?: 0
            val mine = today?.won == true && today.attempts == k
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("$k", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Q.text, modifier = Modifier.width(18.dp))
                BoxWithConstraints(Modifier.weight(1f).height(22.dp)) {
                    Box(Modifier.width(maxOf(22.dp, maxWidth * (n.toFloat() / most))).fillMaxHeight().clip(RoundedCornerShape(4.dp))
                        .background(if (mine) Q.gold else if (n > 0) Q.sage else Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.CenterEnd) {
                        Text("$n", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White, modifier = Modifier.padding(end = 6.dp))
                    }
                }
            }
        }
    }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("WINS BY ERA", fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = Q.muted)
        val eras = Eras.all.filter { (stats.periodWins[it] ?: 0) > 0 }
        if (eras.isEmpty()) Text("Win a day to start filling this in. Win in ${Eras.GOAL} different eras for the Every Era achievement.",
            fontSize = 14.sp, color = Q.muted)
        for (e in eras) Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).clip(CircleShape).background(Q.era(e)))
            Text(Eras.label(e), fontSize = 14.sp, color = Q.text, modifier = Modifier.weight(1f).padding(start = 8.dp))
            Text("${stats.periodWins[e] ?: 0}", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Q.text)
        }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Stat("$quills", "Quills", Modifier.weight(1f))
        Stat("${stats.hardModeWins}", "Hard wins", Modifier.weight(1f))
        Stat("${stats.mixupsSpotted}", "Mix-ups", Modifier.weight(1f))
    }
    Text("Practice: ${practice.played} played, ${practice.won} won. Practice games don't change your stats, streak, quills or leaderboards.",
        fontSize = 13.sp, color = Q.muted)
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier.card().padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Q.serif(24.sp), color = Q.text)
        Text(label, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Q.muted, maxLines = 1)
    }
}

@Composable
fun AboutScreen(version: String, build: String, quotePage: String?, onLink: (String) -> Unit, onBack: () -> Unit) = Page("About Quotle", "about", onBack) {
    Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        AboutRow("Version", version, "about-version")
        AboutRow("Build", build, "about-build")
        AboutRow("Made by", "runMast", "about-maker")
    }
    Text("When you report a problem, please include the version and build.", fontSize = 13.sp, color = Q.muted)
    Column(Modifier.fillMaxWidth().card()) {
        // The finished quote's page names the answer, so before you finish this goes to quotle.info's front page.
        for ((label, url, tag) in listOf(Triple("Quotle on the web", Quotle.GAME_URL, "link-web"),
            if (quotePage != null) Triple("Who really said today's quote: quotle.info", quotePage, "link-quotle-info")
            else Triple("Who really said it: quotle.info", "https://quotle.info", "link-quotle-info"),
            Triple("More games: Game Shelf", "https://gameshelf.co", "link-shelf"),
            Triple("Privacy", "https://gameshelf.co/privacy/", "link-privacy"))) {
            Text(label, color = Q.gold, fontSize = 16.sp, modifier = Modifier.fillMaxWidth().clickable { onLink(url) }.padding(16.dp).testTag(tag))
        }
    }
    Text("Quotle keeps your games on this ${deviceName()}. It collects nothing, and has no sign-in or ads. It asks quotle.info for new quotes and " +
        "their stories. Leaderboards are Google Play Games.", fontSize = 13.sp, color = Q.muted)
}

@Composable
private fun AboutRow(k: String, v: String, tag: String) {
    Row { Text(k, color = Q.text, modifier = Modifier.weight(1f)); Text(v, color = Q.muted, modifier = Modifier.testTag(tag)) }
}

@Composable
fun HowToScreen(onBack: () -> Unit) = Page("How to play", "how-to", onBack) {
    for ((title, text) in listOf(
        "The goal" to "Name who said today's quote. You have 4 tries. It's the same quote for everyone, and on gameshelf.co/quotle.",
        "Each guess is a clue" to "A wrong guess shows whether that person matches on gender, field (Literature, Speech, Science…) and era. What you've learned stays lit on the What You Know card.",
        "Easy mode helps" to "After each miss, people who can't be the answer leave the list. After 2 misses you get a fact about them, after 3 where they lived. Hard mode has none of that.",
        "Popular mix-ups" to "Some quotes get pinned on the wrong person all the time. Guess one of them and you're told so, with a clue, and it doesn't use a try.",
        "Quills" to "Win to earn quills: 3 for a first-try win, 2 for a second, 1 after that, and 1 more on a 7-day streak. Hold a clue button to spend them: the first letter costs 1, narrowing it to five people costs 2.",
        "After the game" to "Read the story behind the quote from quotle.info: where it really comes from and who it gets wrongly credited to. Hold the quote to hear it read aloud.",
    )) {
        Column(Modifier.fillMaxWidth().card().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, style = Q.serif(18.sp), color = Q.gold)
            Text(text, fontSize = 15.sp, color = Q.text)
        }
    }
    if (LocalWide.current || hasKeyboard()) Column(Modifier.fillMaxWidth().card().padding(16.dp).testTag("how-keyboard"), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("With a keyboard", style = Q.serif(18.sp), color = Q.gold)
        Text("Type part of a name. Return picks the first match, and Return again guesses. The up and down arrows move through the list.",
            fontSize = 15.sp, color = Q.text)
    }
}

/** The first launch: four short cards, then play. */
@Composable
fun TutorialScreen(onDone: () -> Unit, onPage: () -> Unit = {}) {
    var page by rememberSaveable { mutableIntStateOf(0) }
    val pages = listOf(
        Triple("Who said it?", "One quote a day, the same for everyone. Name the person in 4 tries.", "❝"),
        Triple("Every miss is a clue", "A wrong guess tells you if that person matches on gender, field and era. It all stays on the What You Know card.", "💡"),
        Triple("No typing", (if (LocalWide.current) "Pick a person" else "Tap Who Said It, then pick") + " from a list sorted by era. In Easy mode your clues take people out of it.", "👆"),
        Triple("Watch for mix-ups", "Guess someone a quote is famously misattributed to and you'll get a clue, free.", "❗"),
    )
    RoomBackground(Modifier.testTag("tutorial")) {
        // On a tablet the cards keep a phone's reading width in the middle of the screen.
        Column(Modifier.align(Alignment.Center).widthIn(max = 560.dp).fillMaxSize().systemBarsPadding().padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            Text(pages[page].third, fontSize = 60.sp, color = Q.gold)
            Text(pages[page].first, style = Q.serif(30.sp), color = Q.text, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 24.dp).testTag("tutorial-title"))
            Text(pages[page].second, fontSize = 17.sp, color = Q.muted, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 16.dp, start = 6.dp, end = 6.dp))
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 24.dp)) {
                pages.indices.forEach { i ->
                    Box(Modifier.height(8.dp).width(if (i == page) 22.dp else 8.dp).clip(CircleShape)
                        .background(if (i == page) Q.gold else Color.White.copy(alpha = 0.2f)))
                }
            }
            val last = page == pages.size - 1
            GoldButton(if (!last) "Next" else "Let's play", Modifier.testTag("tutorial-next")) { if (!last) { page++; onPage() } else onDone() }
            TextButton(onClick = onDone, modifier = Modifier.padding(top = 8.dp).testTag("tutorial-skip")) { Text("Skip", color = Q.muted) }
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
                     else "Easy: each miss takes non-matching people out of the list, and you get a fact after 2 misses and a place after 3. Hard: no help.",
                    fontSize = 13.sp, color = Q.muted, modifier = Modifier.padding(top = 8.dp))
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
                Text("Set on your ${deviceName()}, and skipped on days you've already played. It may come a few minutes late.",
                    fontSize = 13.sp, color = Q.muted, modifier = Modifier.padding(top = 8.dp))
            }
        },
        confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("reminder-done")) { Text("Done") } })
}

/** Asked once, after the first win: never at launch. */
@Composable
fun AskReminderDialog(onYes: () -> Unit, onNo: () -> Unit) {
    AlertDialog(onDismissRequest = onNo, modifier = Modifier.testTag("ask-reminder"),
        title = { Text("A reminder tomorrow?") },
        text = { Text("Quotle can remind you once a day when the new quote is ready, only on days you haven't played.") },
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
                Text("On Quotle's leaderboards you'll appear as $name.")
                Text("This is your Google Play Games name. You can change it in Play Games.", fontSize = 13.sp, color = Q.muted)
            }
        },
        confirmButton = { TextButton(onClick = onKeep, modifier = Modifier.testTag("name-keep")) { Text("Keep it") } },
        dismissButton = { TextButton(onClick = onChange, modifier = Modifier.testTag("name-change")) { Text("Change name") } })
}
