package com.runmast.quotle.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.engine.Rich
import com.runmast.quotle.engine.Story
import kotlinx.coroutines.delay

/** After the game (as FinishView.swift): the answer pressed in with a wax seal, how you did, and the story from quotle.info. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FinishSheet(model: GameModel, reminderOn: Boolean, onReminder: (Boolean) -> Unit, onShare: () -> Unit, onTrophy: () -> Unit,
                onLink: (String) -> Unit, onClose: () -> Unit) {
    LaunchedEffect(Unit) { model.resultsShown() }
    if (LocalWide.current) {
        // A tablet: a card in the middle of the screen, not a sheet stretched along the bottom.
        CenterCard("finish", 580.dp, tall = false, onClose) { FinishContent(model, reminderOn, onReminder, onShare, onTrophy, onLink, onClose) }
        return
    }
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = state, containerColor = Q.sheet,
        // A long story fills the screen: stop below the clock and battery, or the ✕ sits on top of them.
        modifier = Modifier.statusBarsPadding().testTag("finish"),
        dragHandle = null) { FinishContent(model, reminderOn, onReminder, onShare, onTrophy, onLink, onClose) }
}

@Composable
private fun FinishContent(model: GameModel, reminderOn: Boolean, onReminder: (Boolean) -> Unit, onShare: () -> Unit, onTrophy: () -> Unit,
                          onLink: (String) -> Unit, onClose: () -> Unit) {
    run {
        val game = model.game
        val s = model.store.stats
        Box {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Text("QUOTLE #${game.quote.number} · ${if (game.won) "GOT IT IN ${game.attempts}" else if (game.gaveUp) "GAVE UP" else "NOT THIS TIME"}",
                    fontSize = 13.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = Q.muted, modifier = Modifier.padding(top = 26.dp))
                Seal(game.won, initial(game.quote.name), Modifier.padding(top = 14.dp))
                Text(game.quote.name, style = Q.serif(28.sp), color = Q.gold, textAlign = TextAlign.Center,
                    modifier = Modifier.padding(top = 10.dp).testTag("answer"))
                Text("${game.quote.category} · ${Eras.label(game.quote.period)}", fontSize = 14.sp, color = Q.muted, modifier = Modifier.padding(top = 2.dp))
                Text("“${game.quote.shownText}”", style = Q.serif(16.sp, FontWeight.Medium).copy(fontStyle = FontStyle.Italic),
                    color = Q.text.copy(alpha = 0.85f), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 12.dp, start = 6.dp, end = 6.dp))

                if (game.practice) {
                    InfoRow("🕘", "Practice game", "Doesn't change your stats, streak or quills", Modifier.padding(top = 18.dp))
                } else {
                    Row(Modifier.padding(top = 18.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Stat("${s.gamesPlayed}", "PLAYED", Modifier.weight(1f))
                        Stat("${s.winPercent}%", "WON", Modifier.weight(1f))
                        Stat("${s.currentStreak}", "STREAK", Modifier.weight(1f))
                        Stat(if (model.quillsEarned > 0) "+${model.quillsEarned}" else "${model.quills}",
                            if (model.quillsEarned > 0) "QUILLS" else "QUILLS LEFT", Modifier.weight(1f))
                    }
                }

                StorySection(model, onLink, Modifier.padding(top = 18.dp))

                if (!game.practice) Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    val st = model.standing
                    InfoRow("🏆", "Today's leaderboard",
                        if (st != null) "Google Play Games · ${"%,d".format(st.players)} players" else "Google Play Games: tap to see where you placed",
                        trailing = { if (st != null) Text("Top ${st.topPercent}%", color = Q.good, fontWeight = FontWeight.Bold) },
                        modifier = Modifier.clickable(onClick = onTrophy).testTag("standing"))
                    InfoRow("📚", if (model.savedForShelf) "Saved for Game Shelf" else "Not saved for Game Shelf",
                        if (model.savedForShelf) "Game Shelf reads it from here, no copying or pasting" else "Quotle couldn't save it on this ${deviceName()}",
                        trailing = { Text(if (model.savedForShelf) "✓" else "!", color = if (model.savedForShelf) Q.good else Q.gold, fontWeight = FontWeight.Bold) })
                    if (game.won || model.store.reminderAsked || reminderOn) InfoRow("⏰", "Remind me tomorrow", "Only if you haven't played yet",
                        trailing = { Switch(reminderOn, onCheckedChange = onReminder, modifier = Modifier.testTag("reminder-switch"),
                            colors = SwitchDefaults.colors(checkedTrackColor = Q.sage)) })
                }
                GoldButton("Share result", Modifier.padding(top = 18.dp).testTag("share"), onShare)
                TextButton(onClick = onClose, modifier = Modifier.padding(top = 4.dp).testTag("close-finish")) {
                    Text("Back to the quote", color = Q.muted, fontSize = 16.sp)
                }
                if (!game.practice) Countdown()
                Spacer(Modifier.navigationBarsPadding())
            }
            // Always in reach, however far down the story you've read.
            Box(Modifier.align(Alignment.TopEnd).padding(top = 14.dp, end = 16.dp).size(36.dp).clip(CircleShape)
                .background(Color.White.copy(alpha = 0.08f)).border(1.dp, Q.line, CircleShape).clickable(onClick = onClose)
                .semantics { contentDescription = "Close the story" }.testTag("finish-x"), contentAlignment = Alignment.Center) {
                Text("✕", color = Q.text, fontWeight = FontWeight.Bold)
            }
        }
    }
}

/** The wax seal: pressed in on a win, gray on a loss. */
@Composable
private fun Seal(won: Boolean, letter: String, modifier: Modifier) {
    val press = remember { Animatable(0f) }
    LaunchedEffect(Unit) { delay(150); press.animateTo(1f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMediumLow)) }
    val colors = if (won) listOf(Color(0xFFD64F4F), Color(0xFF8F2626)) else listOf(Color(0xFF6B6160), Color(0xFF403836))
    Box(modifier.size(88.dp).scale(1.6f - 0.6f * press.value).graphicsLayer { alpha = press.value.coerceIn(0f, 1f) }
        .shadow(14.dp, CircleShape, ambientColor = if (won) Q.wine else Color.Black, spotColor = if (won) Q.wine else Color.Black)
        .clip(CircleShape).background(Brush.radialGradient(colors, center = Offset(80f, 70f), radius = 170f))
        .border(5.dp, Color.White.copy(alpha = 0.1f), CircleShape), contentAlignment = Alignment.Center) {
        Text(letter, style = Q.serif(36.sp), color = Color(0xFFF2D4BF))
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier.card().padding(vertical = 10.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Q.serif(21.sp), color = Q.text)
        Text(label, fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.8.sp, color = Q.muted, maxLines = 1)
    }
}

@Composable
fun InfoRow(icon: String, title: String, detail: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit = {}) {
    Row(modifier.fillMaxWidth().card().padding(horizontal = 15.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Text(icon, fontSize = 17.sp)
        }
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Q.text)
            Text(detail, fontSize = 12.5.sp, color = Q.muted)
        }
        trailing()
    }
}

/** quotle.info's light HTML as styled text with tappable links. */
fun rich(html: String, onLink: (String) -> Unit): AnnotatedString = buildAnnotatedString {
    for (r in Rich.runs(html)) {
        val style = SpanStyle(fontWeight = if (r.bold) FontWeight.Bold else null, fontStyle = if (r.italic) FontStyle.Italic else null)
        if (r.link != null) {
            withLink(LinkAnnotation.Clickable(r.link, TextLinkStyles(SpanStyle(color = Q.gold))) { onLink(r.link) }) { withStyle(style) { append(r.text) } }
        } else withStyle(style) { append(r.text) }
    }
}

/** The story behind the quote, read natively: quotle.info's research when it can be had, else the website's short history. */
@Composable
fun StorySection(model: GameModel, onLink: (String) -> Unit, modifier: Modifier) {
    val quote = model.game.quote
    val story = model.story
    Column(modifier.fillMaxWidth().card().padding(16.dp).testTag("story"), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        when {
            story != null -> {
                if (!story.isVerified) {
                    val label = Rich.text(story.answer?.label ?: "")
                    Callout(if (story.rightPerson(quote)) "🧐 Right person, but not quite these words"
                            else "🧐 " + label.ifEmpty { "The attribution is disputed" }, story.answer?.sourceLine, onLink)
                } else story.answer?.sourceLine?.let { Section("📜 Where it comes from", listOf(it), onLink) }
                story.misattribution?.let { check ->
                    if (check.intro != null || check.items.isNotEmpty()) {
                        Section("🔀 " + Rich.text(check.heading ?: "").ifEmpty { "The fact-check" },
                            listOfNotNull(check.intro) + check.items.map { item ->
                                (item.who?.let { "<strong>$it</strong>" } ?: "") + (item.tag?.let { " <em>($it)</em>" } ?: "") +
                                    (if (item.who != null || item.tag != null) " — " else "") + (item.why ?: "")
                            }, onLink)
                    }
                }
                story.context?.takeIf { it.lead.isNotEmpty() }?.let { Section("💬 " + Rich.text(it.heading ?: "").ifEmpty { "The story behind it" }, it.lead, onLink) }
                story.author?.bio?.let { Section("👤 About " + Rich.text(story.author.name ?: "").ifEmpty { quote.name }, listOf(it), onLink) }
                (quote.slug ?: model.library.quote(quote.number)?.slug)?.let { slug ->
                    Text("🔍 Sources on quotle.info", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Q.gold,
                        modifier = Modifier.clickable { onLink(Quotle.pageUrl(slug)) }.testTag("quotle-info-link").padding(vertical = 4.dp))
                }
            }
            model.storyLoading -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Q.gold)
                Text("Finding the story…", color = Q.muted)
            }
            else -> {
                val ctx = model.source.fallbackContext(quote)
                if (ctx != null) {
                    Section("💡 About ${quote.name}", ctx.split("\n\n"), onLink, plain = true)
                    Text("Connect to the internet for the full story from quotle.info.", fontSize = 12.5.sp, color = Q.muted)
                } else {
                    Text("The full story from quotle.info shows here when you're online.", fontSize = 14.sp, color = Q.muted)
                }
            }
        }
    }
}

@Composable
private fun Section(title: String, paragraphs: List<String>, onLink: (String) -> Unit, plain: Boolean = false) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = Q.serif(17.sp), color = Q.gold)
        for (p in paragraphs) Text(if (plain) AnnotatedString(p) else rich(p, onLink), fontSize = 15.sp, lineHeight = 21.sp, color = Q.text.copy(alpha = 0.9f))
    }
}

@Composable
private fun Callout(title: String, line: String?, onLink: (String) -> Unit) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(Q.gold.copy(alpha = 0.12f))
        .drawBehind { drawRect(Q.gold, size = Size(4.dp.toPx(), size.height)) }
        .padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Q.text)
        line?.let { Text(rich(it, onLink), fontSize = 14.5.sp, color = Q.text.copy(alpha = 0.9f)) }
    }
}
