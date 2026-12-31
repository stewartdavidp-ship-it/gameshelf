package com.runmast.wordboxing.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.wordboxing.data.Store
import com.runmast.wordboxing.engine.Bot
import com.runmast.wordboxing.engine.Corner
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Stats

/** Where every match starts: spar the computer, or Pass & Play. */
@Composable
fun HomeScreen(stats: Stats, level: Bot.Level, onComputer: () -> Unit, onPassPlay: () -> Unit, onTrophy: () -> Unit, onMenu: () -> Unit) {
    Column(Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState())) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), horizontalArrangement = Arrangement.End) {
            IconButton(onClick = onTrophy, modifier = Modifier.testTag("leaderboards")) { Text("🏆", fontSize = 20.sp) }
            IconButton(onClick = onMenu, modifier = Modifier.testTag("menu")) { Icon(Icons.Default.Menu, contentDescription = "Menu", tint = WB.ink) }
        }
        val layout = LocalGameLayout.current
        val t = layout.textScale
        if (layout.wide) Spacer(Modifier.weight(1f))
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("🥊", fontSize = (62 * t).sp)
            Text("WORD BOXING", style = WB.title((38 * t * t).sp).copy(letterSpacing = 3.sp,
                brush = Brush.verticalGradient(listOf(Color.White, Color(0xFFD9CFB8)))), modifier = Modifier.testTag("home-title"))
            Text("FIVE LETTERS · THREE ROUNDS", style = WB.label((13 * t).sp).copy(letterSpacing = 2.sp), color = WB.muted)
        }
        Ropes(Modifier.padding(vertical = 20.dp))
        Column(Modifier.readingWidth().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ChoiceCard("🤖", "Spar the computer", "${level.label}: ${level.blurb}", WB.red, "home-computer", hot = true, onClick = onComputer)
            ChoiceCard("📱", "Pass & Play", "Two players, one ${deviceWord()}. Hold to reveal, so nobody peeks.", WB.blue, "home-passplay", onClick = onPassPlay)
        }
        Row(Modifier.readingWidth().padding(20.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.Black.copy(alpha = 0.3f))
            .padding(horizontal = 16.dp, vertical = 12.dp)) {
            Column(Modifier.weight(1f)) {
                Text("Your record", style = WB.text(14.sp), color = WB.muted)
                Text("${stats.wins}–${stats.losses}", style = WB.text(20.sp, FontWeight.Black), color = WB.gold, modifier = Modifier.testTag("home-record"))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("Win streak", style = WB.text(14.sp), color = WB.muted)
                Text(if (stats.streak > 0) "🔥 ${stats.streak}" else "0", style = WB.text(20.sp, FontWeight.Black), color = WB.gold)
            }
        }
        if (layout.wide) Spacer(Modifier.weight(2f))
    }
}

/** Before a match on this phone: the computer's level (or the two names) and the rules. */
@Composable
fun SetupScreen(store: Store, passPlay: Boolean, onStart: () -> Unit, onBack: () -> Unit) {
    var level by remember { mutableStateOf(store.level) }
    var mode by remember { mutableStateOf(store.mode) }
    var red by remember { mutableStateOf(store.redName) }
    var blue by remember { mutableStateOf(store.blueName) }
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        Row(Modifier.padding(horizontal = 12.dp)) { BackButton(onClick = onBack) }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).readingWidth().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (passPlay) "Pass & Play" else "Spar the computer", style = WB.title(32.sp), color = WB.ink, modifier = Modifier.testTag("setup-title"))
            if (passPlay) {
                Section("CORNERS")
                NameField("Red corner", red, Corner.red, "name-red") { red = it; store.redName = it }
                NameField("Blue corner", blue, Corner.blue, "name-blue") { blue = it; store.blueName = it }
            } else {
                Section("OPPONENT")
                for (l in Bot.Level.entries) Option(l.label, l.blurb, level == l, "level-${l.name}") { level = l; store.level = l }
            }
            Section("RULES")
            for (m in Mode.entries) Option(m.label, m.blurb, mode == m, "mode-${m.name}") { mode = m; store.mode = m }
            Spacer(Modifier.height(4.dp))
            BigButton("Ding ding!", "setup-start", onClick = onStart)
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun Section(t: String) = Text(t, style = WB.label(12.sp), color = WB.muted, modifier = Modifier.padding(top = 10.dp))

@Composable
private fun Option(title: String, detail: String, selected: Boolean, tag: String, onPick: () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Row(Modifier.fillMaxWidth().clip(shape).background(if (selected) WB.gold.copy(alpha = 0.1f) else WB.card)
        .border(1.dp, if (selected) WB.gold.copy(alpha = 0.5f) else WB.cardLine, shape)
        .clickable(role = Role.RadioButton, onClick = onPick).semantics { this.selected = selected }.testTag(tag).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        RadioButton(selected = selected, onClick = null, colors = RadioButtonDefaults.colors(selectedColor = WB.gold, unselectedColor = WB.muted))
        Column(Modifier.weight(1f)) {
            Text(title, style = WB.text(17.sp, FontWeight.ExtraBold), color = WB.ink)
            Text(detail, style = WB.text(13.sp), color = WB.muted)
        }
    }
}

@Composable
private fun NameField(label: String, value: String, c: Corner, tag: String, onChange: (String) -> Unit) {
    OutlinedTextField(value, { onChange(it.take(14)) }, label = { Text(label) }, singleLine = true,
        leadingIcon = { Box(Modifier.size(14.dp).clip(RoundedCornerShape(7.dp)).background(WB.corner(c))) },
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, autoCorrectEnabled = false),
        textStyle = TextStyle(fontWeight = FontWeight.Bold, fontSize = 17.sp, color = WB.ink),
        modifier = Modifier.fillMaxWidth().testTag(tag))
}

/** The menu: how to play, the leaderboards, vibration and About. */
@Composable
fun MenuScreen(hapticsOn: Boolean, onHowTo: () -> Unit, onTrophy: () -> Unit, onHaptics: (Boolean) -> Unit, onAbout: () -> Unit, onBack: () -> Unit) =
    Page("Menu", "menu-page", onBack) {
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(WB.card)) {
            MenuRow("❓", "How to play", "menu-howto", onHowTo)
            MenuRow("🏆", "Leaderboards", "menu-leaderboards", onTrophy)
            Row(Modifier.fillMaxWidth().toggleable(value = hapticsOn, role = Role.Switch, onValueChange = onHaptics).testTag("menu-haptics")
                .padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("📳", fontSize = 18.sp); Spacer(Modifier.width(14.dp))
                Text("Vibration", style = WB.text(16.sp), color = WB.ink, modifier = Modifier.weight(1f))
                Switch(hapticsOn, onCheckedChange = null, colors = SwitchDefaults.colors(checkedTrackColor = WB.gold, checkedThumbColor = WB.goldInk))
            }
            MenuRow("ℹ️", "About Word Boxing", "menu-about", onAbout)
        }
    }

@Composable
private fun MenuRow(icon: String, title: String, tag: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).testTag(tag).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(icon, fontSize = 18.sp); Spacer(Modifier.width(14.dp))
        Text(title, style = WB.text(16.sp), color = WB.ink, modifier = Modifier.weight(1f))
        Text("›", fontSize = 20.sp, color = WB.muted)
    }
}

@Composable
fun HowToScreen(onBack: () -> Unit) = Page("How to play", "howto", onBack) {
    for ((icon, text) in listOf(
        "🥊" to "Each corner picks a secret five-letter word. Letters score points like a word game; the lower total swings first.",
        "🔍" to "Any letter of their word that's also in yours shows from the start.",
        "👊" to "On your turn, tap a letter to jab. Every copy of it in their word is uncovered. Then it's their swing.",
        "💥" to "Think you know it? Hold the knockout button, fill in the blanks and throw it. Right wins the round. Wrong loses it.",
        "🏆" to "Win two rounds to win the match.",
        "🎯" to "Advanced: plan all three words up front, and no letter can be in two of them.",
    )) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(icon, fontSize = 22.sp)
            Text(text, style = WB.text(16.sp), color = WB.ink)
        }
    }
}

@Composable
fun AboutScreen(version: String, build: String, onLink: (String) -> Unit, onBack: () -> Unit) = Page("About Word Boxing", "about", onBack) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(WB.card).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        AboutRow("Version", version, "about-version")
        AboutRow("Build", build, "about-build")
        AboutRow("Made by", "runMast", "about-maker")
    }
    Text("When you report a problem, please include the version and build.", style = WB.text(13.sp), color = WB.muted)
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(WB.card)) {
        for ((label, url, tag) in listOf(Triple("Play on the web", "https://gameshelf.co/wordboxing/", "link-web"),
            Triple("More games: Game Shelf", "https://gameshelf.co/", "link-shelf"),
            Triple("Privacy", "https://gameshelf.co/privacy/", "link-privacy"))) {
            Text(label, color = WB.gold, fontSize = 16.sp, modifier = Modifier.fillMaxWidth().clickable { onLink(url) }.padding(16.dp).testTag(tag))
        }
    }
    Text("Word Boxing by GameShelf keeps your record on this ${deviceWord()}. It collects nothing, and has no sign-in or ads. Leaderboards are Google Play Games.",
        style = WB.text(13.sp), color = WB.muted)
}

@Composable
private fun AboutRow(k: String, v: String, tag: String) {
    Row { Text(k, color = WB.ink, modifier = Modifier.weight(1f)); Text(v, color = WB.muted, modifier = Modifier.testTag(tag)) }
}

/** A pushed page: back button, title, scrolling content. */
@Composable
fun Page(title: String, tag: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().systemBarsPadding().testTag(tag)) {
        Row(Modifier.padding(horizontal = 12.dp)) { BackButton(onClick = onBack) }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).readingWidth(640.dp).padding(horizontal = 20.dp).padding(bottom = 30.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(title, style = WB.title(30.sp), color = WB.ink)
            content()
        }
    }
}

/** Shown once, after the first Play Games sign-in: the name other players see on the leaderboards (as Slate's card). */
@Composable
fun NameCard(name: String, onChange: () -> Unit, onKeep: () -> Unit) {
    AlertDialog(onDismissRequest = onKeep, modifier = Modifier.testTag("name-card"),
        title = { Text("Your leaderboard name") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("On Word Boxing's leaderboards you'll appear as $name.")
                Text("This is your Google Play Games name. You can change it in Play Games.", fontSize = 13.sp, color = WB.muted)
            }
        },
        confirmButton = { TextButton(onClick = onKeep, modifier = Modifier.testTag("name-keep")) { Text("Keep it") } },
        dismissButton = { TextButton(onClick = onChange, modifier = Modifier.testTag("name-change")) { Text("Change name") } })
}

/** A short message at the bottom of the screen. */
@Composable
fun Toast(text: String, modifier: Modifier = Modifier) {
    Text(text, style = WB.text(15.sp, FontWeight.SemiBold), color = WB.ink, textAlign = TextAlign.Center,
        modifier = modifier.padding(24.dp).clip(RoundedCornerShape(14.dp)).background(Color(0xF0252833)).padding(horizontal = 18.dp, vertical = 12.dp)
            .testTag("toast"))
}
