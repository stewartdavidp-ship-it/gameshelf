package com.runmast.wordboxing.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.wordboxing.engine.Corner
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Phase
import com.runmast.wordboxing.engine.RoundEnd
import com.runmast.wordboxing.engine.Rules
import com.runmast.wordboxing.engine.Words
import com.runmast.wordboxing.services.Haptics
import kotlin.random.Random

/** A match on this phone, against the computer or Pass & Play (the iPhone app's LocalMatchView). */
@Composable
fun LocalMatchScreen(match: LocalMatch, haptics: Haptics, onRematch: (LocalMatch) -> Unit, onShare: (String) -> Unit, onHome: () -> Unit) {
    @Suppress("UNUSED_VARIABLE") val v = match.version // redraw on every move
    var confirmForfeit by remember { mutableStateOf(false) }
    val d = match.duel
    val leave = { if (d.guessCount == 0 && d.round == 1 && match.stage !is LocalMatch.Stage.RoundOver) { match.stop(); onHome() } else confirmForfeit = true }
    androidx.activity.compose.BackHandler(enabled = match.stage != LocalMatch.Stage.MatchOver) { leave() }

    Column(Modifier.fillMaxSize().systemBarsPadding()) {
        if (match.stage != LocalMatch.Stage.MatchOver) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                BackButton("Leave", tag = "leave") { leave() }
                Text(if (match.isPassPlay) "PASS & PLAY" else "VS ${d.blue.name.uppercase()}", style = WB.label(12.sp), color = WB.muted,
                    textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
                Text(d.mode.label, style = WB.label(12.sp), color = WB.muted, textAlign = TextAlign.End, modifier = Modifier.width(80.dp))
            }
        }
        Box(Modifier.weight(1f)) {
            when (val st = match.stage) {
                is LocalMatch.Stage.Pick -> key("pick-${st.corner}-${d.round}") {
                    HoldsFocus {
                        if (d.mode == Mode.advanced && d.round == 1) PlanWordsScreen(st.corner, d[st.corner].name, haptics) { match.submitPlan(it, st.corner) }
                        else PickWordScreen(st.corner, d[st.corner].name, d.round, haptics) { match.submitWord(it, st.corner) }
                    }
                }
                is LocalMatch.Stage.Handoff -> key("handoff-${st.to}-${st.thenFight}-${d.guessCount}") {
                    HandoffScreen(st.to, d[st.to].name,
                        if (st.thenFight) "${d[st.to].name}'s turn to swing." else "${d[st.to].name} picks a secret word next.",
                        haptics, match::revealed)
                }
                LocalMatch.Stage.Fight -> HoldsFocus { FightScreen(match, haptics) }
                LocalMatch.Stage.RoundOver -> RoundOverScreen(match)
                LocalMatch.Stage.MatchOver -> FinishScreen(match, onRematch = { onRematch(match.rematch()) }, onShare = onShare, onHome = onHome)
            }
        }
    }

    if (confirmForfeit) {
        AlertDialog(onDismissRequest = { confirmForfeit = false }, modifier = Modifier.testTag("forfeit-dialog"),
            title = { Text("Leave this match?") },
            text = { Text(if (match.isPassPlay) "The corner whose turn it is loses the match." else "It counts as a loss.") },
            confirmButton = { TextButton(onClick = { confirmForfeit = false; match.forfeit() }, modifier = Modifier.testTag("forfeit-yes")) {
                Text("Forfeit the match", color = WB.red) } },
            dismissButton = { TextButton(onClick = { confirmForfeit = false }, modifier = Modifier.testTag("forfeit-no")) { Text("Keep boxing") } })
    }
}

/** Whose corner it is, over the word you pick: "MAYA'S CORNER", or "YOUR CORNER" against the computer, where your name is "You". */
internal fun cornerTitle(name: String) = if (name.equals("You", ignoreCase = true)) "YOUR CORNER" else "${name.uppercase()}'S CORNER"

/**
 * Pick your secret word on a keyboard that shows each letter's points. The total updates as you type; the lower total swings
 * first. 🎲 deals a random everyday word. Not a word: the tiles shake with a dull buzz.
 */
@Composable
fun PickWordScreen(corner: Corner, name: String, round: Int, haptics: Haptics, onDone: (String) -> Boolean) {
    var letters by rememberSaveable { mutableStateOf("") }
    var shake by remember { mutableIntStateOf(0) }
    var problem by remember { mutableStateOf<String?>(null) }
    val layout = LocalGameLayout.current
    val t = layout.textScale
    fun type(ch: Char) { if (letters.length >= 5) haptics.nope() else { haptics.key(); letters += ch; problem = null } }
    fun erase() { if (letters.isNotEmpty()) { letters = letters.dropLast(1); problem = null } }
    fun submit() {
        if (!Words.shared.canPick(letters)) { shake++; problem = "✗ ${pickStatus(letters)}"; haptics.nope() }
        else if (!onDone(letters)) { shake++; haptics.nope() }
    }
    OnHardwareKey { key ->
        when (val e = HardwareKeys.entry(key, ready = letters.length == 5)) {
            is HardwareKeys.Entry.Type -> type(e.c)
            HardwareKeys.Entry.Erase -> erase()
            HardwareKeys.Entry.Submit -> submit()
            else -> return@OnHardwareKey key == HardwareKeys.Key.Enter
        }
        true
    }
    MatchPanes(top = {
        Column(Modifier.padding(top = 12.dp, start = 20.dp, end = 20.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(if (round > 1) "ROUND $round" else cornerTitle(name), style = WB.label((12 * t).sp), color = WB.corner(corner),
                modifier = Modifier.testTag("pick-corner"))
            Text("Pick your word", style = WB.title((32 * t).sp), color = WB.ink, modifier = Modifier.testTag("pick-title"))
            Text("Five letters. Your opponent has to find it.", style = WB.text((14 * t).sp), color = WB.muted, textAlign = TextAlign.Center)
        }
        Spacer(Modifier.height(22.dp))
    }, words = {
        TileRow((0 until 5).map { letters.getOrNull(it) },
            (0 until 5).map { if (it < letters.length) TileLook.plain else if (it == letters.length) TileLook.entry else TileLook.blank },
            size = layout.pickTile, points = true, shake = shake, tag = "pick")
        Row(Modifier.padding(horizontal = 20.dp).padding(top = 18.dp).widthIn(max = 520.dp).height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Stat("${Rules.score(letters)}", "POINTS", "pick-points", Modifier.weight(1f).fillMaxHeight())
            Stat(problem ?: if (letters.length == 5) pickStatus(letters) else "${5 - letters.length} to go",
                "LOWER TOTAL SWINGS FIRST", "pick-status", Modifier.weight(1f).fillMaxHeight(), small = true)
        }
    }, controls = {
        Row(Modifier.padding(horizontal = 20.dp).padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(56.dp).clip(RoundedCornerShape(18.dp)).background(Color.White.copy(alpha = 0.08f))
                .clickable(role = Role.Button) { letters = Words.shared.everyday.randomOrNull() ?: "BOXER"; problem = null; haptics.tick() }
                .testTag("pick-random").semantics { contentDescription = "Random word" }, contentAlignment = Alignment.Center) {
                Text("🎲", fontSize = 26.sp)
            }
            BigButton("Lock it in", "pick-submit", Modifier.weight(1f), enabled = letters.length == 5, onClick = ::submit)
        }
        LetterKeyboard(showPoints = true, onDelete = ::erase, onKey = ::type)
    })
}

/** A blocked word (slurs and crude words, which the other boxer would see) is refused like a non-word and says so. */
private fun pickStatus(w: String) = when {
    Words.shared.canPick(w) -> "✓ a word"
    w in Words.shared.blocked -> "not allowed"
    else -> "not a word"
}

/**
 * Advanced mode: plan all three words up front. No letter may appear in two of them; a repeated letter lights up in both words
 * as you type it. The message under the rows is the website's own (validatePlan).
 */
@Composable
fun PlanWordsScreen(corner: Corner, name: String, haptics: Haptics, onDone: (List<String>) -> Boolean) {
    var words by rememberSaveable { mutableStateOf(listOf("", "", "")) }
    var row by rememberSaveable { mutableIntStateOf(0) }
    var shake by remember { mutableIntStateOf(0) }
    val check = Rules.checkPlan(words)
    val repeated = check.repeated.toSet()
    val layout = LocalGameLayout.current
    val t = layout.textScale
    fun type(ch: Char) {
        if (words[row].length >= 5) { haptics.nope(); return }
        haptics.key()
        val next = words.toMutableList().also { it[row] = it[row] + ch }
        words = next
        if (next[row].length == 5) (0 until 3).firstOrNull { next[it].length < 5 }?.let { row = it }
    }
    fun erase() {
        var r = row
        if (words[r].isEmpty() && r > 0) r -= 1
        if (words[r].isNotEmpty()) words = words.toMutableList().also { it[r] = it[r].dropLast(1) }
        row = r
    }
    fun submit() { if (!onDone(words)) { shake++; haptics.nope() } }
    OnHardwareKey { key ->
        when (val e = HardwareKeys.entry(key, ready = check.ok)) {
            is HardwareKeys.Entry.Type -> type(e.c)
            HardwareKeys.Entry.Erase -> erase()
            HardwareKeys.Entry.Submit -> submit()
            HardwareKeys.Entry.RowUp -> if (row > 0) { row--; haptics.tick() }
            HardwareKeys.Entry.RowDown -> if (row < 2) { row++; haptics.tick() }
            HardwareKeys.Entry.Nothing -> return@OnHardwareKey key == HardwareKeys.Key.Enter
        }
        true
    }
    MatchPanes(top = {
        Column(Modifier.padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("${cornerTitle(name)} · ADVANCED", style = WB.label((12 * t).sp), color = WB.corner(corner))
            Text("Plan three words", style = WB.title((30 * t).sp), color = WB.ink, modifier = Modifier.testTag("plan-title"))
            Text("One per round. No letter can be in two words.", style = WB.text((14 * t).sp), color = WB.muted)
        }
    }, words = {
        Column(Modifier.padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (r in 0 until 3) {
                val w = words[r]
                Row(Modifier.clip(RoundedCornerShape(14.dp)).background(if (row == r) Color.White.copy(alpha = 0.06f) else Color.Transparent)
                    .selectable(selected = row == r, role = Role.Tab) { row = r; haptics.tick() }.testTag("plan-row-$r").padding(8.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("R${r + 1}", style = WB.label((12 * t).sp), color = if (row == r) WB.gold else WB.muted, modifier = Modifier.width(26.dp))
                    TileRow((0 until 5).map { w.getOrNull(it) }, (0 until 5).map { i ->
                        if (i < w.length) (if (w[i] in repeated || r in check.badWords) TileLook.wrong else TileLook.plain)
                        else if (row == r && i == w.length) TileLook.entry else TileLook.blank
                    }, size = layout.planTile, shake = if (row == r) shake else 0, tag = "plan$r")
                }
            }
        }
        Text(if (words.all { it.isEmpty() }) "Enter all 3 words" else check.message, style = WB.text((14 * t).sp, FontWeight.SemiBold),
            color = if (check.ok) WB.ok else if (check.badWords.isEmpty() && repeated.isEmpty()) WB.muted else WB.red,
            textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 20.dp).padding(top = 10.dp).testTag("plan-message"))
        val used = words.joinToString("").toSet()
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            for (c in Rules.alphabet) Text("$c", fontSize = if (layout.wide) 14.sp else 11.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center,
                color = if (c in used) WB.gold else WB.muted.copy(alpha = 0.35f), modifier = Modifier.width(if (layout.wide) 16.dp else 11.dp))
        }
    }, controls = {
        BigButton("Lock in all three", "plan-submit", Modifier.padding(horizontal = 20.dp).padding(bottom = 12.dp), enabled = check.ok, onClick = ::submit)
        LetterKeyboard(showPoints = true, onDelete = ::erase, onKey = ::type)
    })
}

/** The fight, from the viewer's eyes: tap a letter to jab, hold to throw the knockout. */
@Composable
fun FightScreen(match: LocalMatch, haptics: Haptics) {
    val d = match.duel
    val me = match.viewer
    val myTurn = d.phase == Phase.Fight && d.turn == me && !match.waitingToPass
    val theirs = d.view(me)
    val free = d.free(me)
    val myWord = d[me].word
    val myDamage = d[me.other].revealed
    val guessed = d[me].guessed
    val theirName = d[me.other].name
    var solving by remember { mutableStateOf(false) }
    var entry by remember { mutableStateOf(List<Char?>(5) { null }) }
    var shake by remember { mutableIntStateOf(0) }
    LaunchedEffect(myTurn) { if (!myTurn) solving = false }

    val beat = match.beat
    val landed = if (beat != null && beat.by == me) beat.hit else emptyList()
    val flip = remember { Animatable(0f) }
    LaunchedEffect(beat?.id) { if (landed.isNotEmpty()) { flip.snapTo(0f); flip.animateTo(1f, tween(450)) } }

    val whose = if (d.turn == me) me else me.other
    val nextBlank = (0 until 5).firstOrNull { theirs[it] == null && entry[it] == null }

    val layout = LocalGameLayout.current
    val t = layout.textScale
    val keyState = { c: Char ->
        when {
            solving -> KeyState.normal
            c in theirs -> KeyState.got
            c in guessed -> KeyState.missed
            c in myWord -> KeyState.missed // a letter of your own word would already show
            else -> KeyState.normal
        }
    }
    val word = (0 until 5).map { theirs[it] ?: entry[it] }
    fun tapped(c: Char) {
        if (!solving) { match.guess(c); return }
        val i = (0 until 5).firstOrNull { theirs[it] == null && entry[it] == null }
        if (i == null) haptics.nope() else { haptics.key(); entry = entry.toMutableList().also { it[i] = c } }
    }
    fun eraseBlank() { (0 until 5).lastOrNull { entry[it] != null }?.let { i -> entry = entry.toMutableList().also { it[i] = null } } }
    fun openKnockout() { entry = List(5) { null }; solving = true }
    fun closeKnockout() { solving = false; haptics.tick() }
    fun throwKnockout() {
        val w = word.filterNotNull().joinToString("")
        if (!Words.shared.isWord(w)) { shake++; haptics.nope() } else { solving = false; match.solve(w) }
    }
    OnHardwareKey { key ->
        when (val f = HardwareKeys.fight(key, myTurn, solving, full = null !in word) { keyState(it) != KeyState.normal }) {
            is HardwareKeys.Fight.Jab -> tapped(f.c)
            is HardwareKeys.Fight.Fill -> tapped(f.c)
            HardwareKeys.Fight.Erase -> eraseBlank()
            HardwareKeys.Fight.Open -> openKnockout()
            HardwareKeys.Fight.Throw -> throwKnockout()
            HardwareKeys.Fight.Close -> closeKnockout()
            HardwareKeys.Fight.Nothing -> return@OnHardwareKey key is HardwareKeys.Key.Letter || key == HardwareKeys.Key.Enter
        }
        true
    }

    MatchPanes(top = {
        Box(Modifier.padding(horizontal = 20.dp).padding(top = 4.dp)) {
            CornerBar(d.red.name, d.blue.name, d.red.wins, d.blue.wins, d.round, d.turn)
        }
        Text(banner(match, me, deviceWord()), style = WB.text((16 * t).sp, FontWeight.ExtraBold), color = WB.ink, textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = 20.dp).padding(top = 12.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp))
                .background(Brush.horizontalGradient(listOf(WB.corner(whose).copy(alpha = 0.35f), WB.corner(whose).copy(alpha = 0.12f))))
                .border(1.dp, WB.corner(whose).copy(alpha = 0.5f), RoundedCornerShape(14.dp)).padding(vertical = 10.dp).testTag("fight-banner"))
    }, words = {
        Text(if (solving) "THROW THE KNOCKOUT: FILL THE BLANKS" else "${theirName.uppercase()}'S WORD", style = WB.label((11 * t).sp),
            color = if (solving) WB.gold else WB.muted, modifier = Modifier.padding(top = 14.dp, bottom = 8.dp))
        val sx = remember { Animatable(0f) }
        LaunchedEffect(shake) { if (shake > 0) { sx.snapTo(0f); sx.animateTo(1f, tween(400)); sx.snapTo(0f) } }
        Row(Modifier.graphicsLayer { translationX = 9.dp.toPx() * kotlin.math.sin(sx.value * Math.PI.toFloat() * 4) }.testTag("their-word"),
            horizontalArrangement = Arrangement.spacedBy(if (layout.wide) layout.theirTile * 0.13f else 8.dp)) {
            for (i in 0 until 5) {
                val known = theirs[i]
                val typed = entry[i]
                val look = if (known != null) (if (free[i]) TileLook.free else TileLook.hit)
                    else if (solving) (if (i == nextBlank) TileLook.entry else TileLook.plain) else TileLook.blank
                val hitNow = i in landed
                Tile(known ?: if (solving) typed else null, look, layout.theirTile, ring = hitNow && flip.value < 1f,
                    modifier = Modifier.graphicsLayer { if (hitNow) rotationX = 360f * flip.value; if (hitNow) cameraDistance = 12 * density }
                        .testTag("their-$i").semantics { contentDescription = known?.toString() ?: if (solving) (typed?.toString() ?: "blank") else "hidden" })
            }
        }
        Text("YOUR WORD", style = WB.label((11 * t).sp), color = WB.muted, modifier = Modifier.padding(top = if (layout.wide) 28.dp else 16.dp, bottom = 8.dp))
        TileRow(myWord.map { it }, (0 until 5).map { if (myDamage.getOrElse(it) { false }) TileLook.damaged else TileLook.mine }, size = layout.myTile, tag = "mine")
        val n = myDamage.count { it }
        Text(if (n == 0) "$theirName can't see any of your letters yet" else "$theirName can see $n of your 5 letters",
            style = WB.text((12.5f * t).sp), color = WB.muted, modifier = Modifier.padding(top = 8.dp).testTag("damage-note"))
    }, controls = {
        Box(Modifier.padding(horizontal = 20.dp).padding(bottom = 12.dp)) {
            when {
                match.waitingToPass -> BigButton("Pass to ${d[d.turn].name}", "pass-phone") { match.pass() }
                solving -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        BigButton("Cancel", "solve-cancel", Modifier.width(if (layout.wide) 150.dp else 110.dp), ButtonStyle.plain, onClick = ::closeKnockout)
                        BigButton("Throw it", "solve-throw", Modifier.weight(1f), ButtonStyle.red, enabled = null !in word, onClick = ::throwKnockout)
                    }
                }
                else -> HoldBar("HOLD TO THROW THE KNOCKOUT", WB.red, "knockout", enabled = myTurn, icon = "🥊",
                    onStart = haptics::holdStart, onCancel = haptics::holdCancel) {
                    haptics.holdSnap(); openKnockout()
                }
            }
        }
        Box(Modifier.alpha(if (myTurn || solving) 1f else 0.55f)) {
            LetterKeyboard(
                state = keyState,
                onDelete = if (solving) ({ eraseBlank() }) else null,
                enabled = myTurn,
                onKey = ::tapped,
            )
        }
    })
}

private fun banner(match: LocalMatch, me: Corner, device: String): String {
    val d = match.duel
    val b = match.beat
    if (match.waitingToPass) {
        val l = b?.letter ?: return "Pass the $device."
        return if (b.hit.isEmpty()) "No $l. Pass the $device." else "$l lands ${if (b.hit.size == 1) "once" else "${b.hit.size} times"}! Pass the $device."
    }
    if (d.turn == me) {
        if (!match.isPassPlay && b != null && b.by == Corner.blue && b.letter != null) {
            return if (b.hit.isEmpty()) "${d.blue.name} jabbed ${b.letter} and missed. Your swing." else "${d.blue.name} landed ${b.letter}! Your swing."
        }
        return if (match.isPassPlay) "${d[me].name}, your swing" else "Your swing"
    }
    if (b != null && b.by == me && b.letter != null) {
        return if (b.hit.isEmpty()) "No ${b.letter}. ${d[me.other].name} is thinking…" else "${b.letter} lands! ${d[me.other].name} is thinking…"
    }
    return "${d[me.other].name} is thinking…"
}

/** Pass & Play: "Pass to Blue. Eyes away." The next player holds to reveal, so a word never flashes at the wrong person. */
@Composable
fun HandoffScreen(to: Corner, name: String, detail: String, haptics: Haptics, onReveal: () -> Unit) {
    val wide = LocalGameLayout.current.wide
    Column(Modifier.fillMaxSize().readingWidth().padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Spacer(Modifier.weight(1f))
        Box(Modifier.size(64.dp).clip(CircleShape).background(WB.corner(to)), contentAlignment = Alignment.Center) { Text("🥊", fontSize = 30.sp) }
        Text("Pass to $name", style = WB.title(34.sp), color = WB.ink, textAlign = TextAlign.Center, modifier = Modifier.testTag("handoff-title"))
        Text("Eyes away, ${to.other.label}.", style = WB.text(17.sp, FontWeight.SemiBold), color = WB.muted)
        Text(detail, style = WB.text(14.sp), color = WB.muted, textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 20.dp))
        if (wide) Spacer(Modifier.height(8.dp)) else Spacer(Modifier.weight(1f))
        HoldBar("$name: hold to reveal", WB.corner(to), "handoff-reveal", ms = 600, onStart = haptics::holdStart, onCancel = haptics::holdCancel) {
            haptics.holdSnap(); onReveal()
        }
        if (wide) Spacer(Modifier.weight(1f)) else Spacer(Modifier.height(24.dp))
    }
}

/** Between rounds: who took it, and both words. */
@Composable
fun RoundOverScreen(match: LocalMatch) {
    val d = match.duel
    val p = d.phase as? Phase.RoundOver ?: return
    val w = p.winner
    val title = if (match.isPassPlay) "${d[w].name} takes it" else if (w == Corner.red) "You take the round" else "${d.blue.name} takes it"
    val subtitle = if (p.how == RoundEnd.wrongSolve) "${d[w.other].name} threw a wrong knockout." else "${d[w].name} found the word."
    val layout = LocalGameLayout.current
    Column(Modifier.fillMaxSize().readingWidth().padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Spacer(Modifier.weight(1f))
        Text(title, style = WB.title(38.sp), color = WB.corner(w), textAlign = TextAlign.Center, modifier = Modifier.testTag("round-title"))
        Text(subtitle, style = WB.text(16.sp, FontWeight.SemiBold), color = WB.muted, textAlign = TextAlign.Center)
        for (c in Corner.entries) Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(d[c].name.uppercase(), style = WB.label(), color = WB.corner(c))
            TileRow(d[c].word.map { it }, List(5) { TileLook.plain }, size = layout.roundTile, points = true, tag = "final-${c.name}")
        }
        Text("${d.red.name} ${d.red.wins} – ${d.blue.wins} ${d.blue.name}", style = WB.text(18.sp, FontWeight.ExtraBold), color = WB.ink)
        if (layout.wide) Spacer(Modifier.height(8.dp)) else Spacer(Modifier.weight(1f))
        BigButton(if (d.mode == Mode.advanced) "Round ${d.round + 1}: ding ding" else "Next round", "next-round") { match.nextRound() }
        if (layout.wide) Spacer(Modifier.weight(1f)) else Spacer(Modifier.height(24.dp))
    }
}

/** The finish: a big K.O. card, the score, and "Saved ✓" once Game Shelf's copy is really on the phone. */
@Composable
fun FinishScreen(match: LocalMatch, onRematch: () -> Unit, onShare: (String) -> Unit, onHome: () -> Unit) {
    val d = match.duel
    val r = match.result
    val w = d.winner ?: Corner.red
    val won = match.isPassPlay || w == Corner.red
    val headline = if (match.isPassPlay) "${d[w].name} wins the match" else if (w == Corner.red) "You beat the ${d.blue.name}" else "The ${d.blue.name} wins this one"
    val accent = if (won) WB.gold else WB.red
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).readingWidth().padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = if (LocalGameLayout.current.wide) Arrangement.Center else Arrangement.Top) {
        Column(Modifier.padding(top = 24.dp).fillMaxWidth().clip(RoundedCornerShape(26.dp))
            .background(Brush.radialGradient(listOf(accent.copy(alpha = 0.3f), Color.Transparent))).background(WB.card)
            .border(1.dp, accent.copy(alpha = 0.35f), RoundedCornerShape(26.dp)).padding(vertical = 26.dp, horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(if (won) "K.O.!" else "DOWN", style = WB.title(62.sp), color = accent, modifier = Modifier.testTag("finish-title"))
            Text(headline, style = WB.text(18.sp, FontWeight.ExtraBold), color = WB.ink, textAlign = TextAlign.Center, modifier = Modifier.testTag("finish-headline"))
            Text(if (match.forfeited) "Forfeit" else "${d.red.wins} – ${d.blue.wins}", style = WB.text(15.sp, FontWeight.SemiBold), color = WB.muted,
                modifier = Modifier.testTag("finish-line"))
        }
        if (d.red.word.isNotEmpty() && d.blue.word.isNotEmpty()) {
            Row(Modifier.padding(top = 20.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                for (c in Corner.entries) Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(d[c].name.uppercase(), style = WB.label(), color = WB.corner(c), maxLines = 1)
                    TileRow(d[c].word.map { it }, List(5) { TileLook.plain }, size = LocalGameLayout.current.finishTile, tag = "end-${c.name}")
                }
            }
        }
        Row(Modifier.padding(top = 20.dp).fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(WB.card).padding(horizontal = 18.dp, vertical = 14.dp)) {
            Text("Game Shelf", style = WB.text(15.sp), color = WB.ink, modifier = Modifier.weight(1f))
            Text(if (match.savedToShelf) "Saved ✓" else "Not saved", style = WB.text(15.sp, FontWeight.ExtraBold),
                color = if (match.savedToShelf) WB.ok else WB.muted, modifier = Modifier.testTag("finish-saved"))
        }
        Column(Modifier.padding(top = 22.dp, bottom = 30.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            BigButton("Rematch", "finish-rematch", onClick = onRematch)
            BigButton("Share", "finish-share", style = ButtonStyle.plain) { onShare(r?.let { com.runmast.wordboxing.data.ShelfPayload.shareText(it, 0) } ?: "🥊 Word Boxing") }
            BigButton("Home", "finish-home", style = ButtonStyle.plain, onClick = onHome)
        }
    }
    if (won) Confetti()
}

/** A burst of gold, red and blue paper. */
@Composable
private fun Confetti() {
    val fall = remember { Animatable(0f) }
    LaunchedEffect(Unit) { fall.animateTo(1f, tween(2200)) }
    if (fall.value >= 1f) return
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val colors = listOf(WB.gold, WB.red, WB.blue, Color.White)
        val rnd = remember { Random(7) }
        val pieces = remember { List(46) { i -> Triple((i * 73 % 100) / 100f, 0.55f + (i % 7) * 0.06f, rnd.nextFloat()) } }
        pieces.forEachIndexed { i, (x, y, spin) ->
            Box(Modifier.offset(x = maxWidth * x, y = (maxHeight * y) * fall.value - 20.dp)
                .graphicsLayer { rotationZ = (i * 47 % 360 + 400 * spin) * fall.value; alpha = 1f - fall.value }
                .size(7.dp, 12.dp).clip(RoundedCornerShape(2.dp)).background(colors[i % 4]))
        }
    }
}
