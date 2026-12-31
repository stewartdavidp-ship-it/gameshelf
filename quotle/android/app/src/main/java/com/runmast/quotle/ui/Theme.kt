package com.runmast.quotle.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.random.Random

/**
 * Quotle's look, the same as the iPhone app's (Theme.swift): a reading room at night. Dark leather and ink, the quote on warm
 * paper, gold serif type, sage for "matches", oxblood for "doesn't".
 */
object Q {
    val paper = Color(0xFFEFE6D2)
    val paperTop = Color(0xFFF3EAD7)
    val paperDeep = Color(0xFFE4D6B9)
    val inkOnPaper = Color(0xFF2A1D14)
    val text = Color(0xFFEFE6D2)
    val muted = Color(0xFFA89C8A)
    val gold = Color(0xFFD4AF37)
    val goldDeep = Color(0xFFB08C29)
    val wine = Color(0xFFA33A3A)
    val sage = Color(0xFF7F9C7A)
    val good = Color(0xFFCFE3C9)
    val bad = Color(0xFFE3B3B3)
    val line = Color(0xFF3B322D)
    val card = Color(0xFF2A2320)
    val sheet = Color(0xFF1B1714)
    val onGold = Color(0xFF1C160F)

    /** One color per era, so a run of guesses shows how close you got in time. */
    fun era(period: String) = when (period) {
        "Ancient" -> Color(0xFFC28C54)
        "1200s", "1300s", "1400s", "1500s" -> Color(0xFFA385B3)
        "1600s" -> Color(0xFF7899C2)
        "1700s" -> Color(0xFF6BA8A3)
        "1800s" -> Color(0xFF94AD6B)
        "1900s" -> Color(0xFFD6A852)
        else -> Color(0xFFD17866)
    }

    val serif = FontFamily.Serif
    fun serif(size: TextUnit, weight: FontWeight = FontWeight.Bold) = TextStyle(fontFamily = FontFamily.Serif, fontWeight = weight, fontSize = size)
}

@Composable
fun QuotleTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Q.gold, onPrimary = Q.onGold, secondary = Q.sage,
            background = Color(0xFF141110), surface = Q.sheet, surfaceContainerHigh = Color(0xFF2A2320),
            surfaceContainer = Color(0xFF221C19), surfaceContainerHighest = Color(0xFF2E2621),
            onSurface = Q.text, onSurfaceVariant = Q.muted, onBackground = Q.text,
        ),
        content = content,
    )
}

/** The room: dark leather with a warm lamp glow from above and a fine grain, drawn once. */
@Composable
fun RoomBackground(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val lamp = listOf(Color(0x29D99E52), Color.Transparent); val glow = listOf(Color(0x1AA33A3A), Color.Transparent)
    Box(
        modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(Color(0xFF211A17), Color(0xFF141110), Color(0xFF0E0C0B))))
            .then(if (LocalWide.current) Modifier.drawBehind {
                // A tablet: the lamp hangs over the middle, whichever way up it is.
                drawRect(Brush.radialGradient(lamp, center = Offset(this.size.width / 2, -80f), radius = this.size.width * 0.75f))
                drawRect(Brush.radialGradient(glow, center = Offset(this.size.width, this.size.height), radius = this.size.width * 0.7f))
            } else Modifier
                .background(Brush.radialGradient(lamp, center = Offset(540f, -80f), radius = 1300f))
                .background(Brush.radialGradient(glow, center = Offset(1200f, 2400f), radius = 1200f))),
    ) {
        Grain()
        content()
    }
}

/** Soft random grain over the leather. */
@Composable
private fun Grain() {
    val dots = remember {
        val r = Random(11)
        List(1400) { Triple(r.nextFloat(), r.nextFloat(), r.nextFloat() * 0.09f) to (r.nextInt(2) == 0) }
    }
    Canvas(Modifier.fillMaxSize()) {
        for ((p, light) in dots) {
            drawRect(if (light) Color.White.copy(alpha = p.third) else Color.Black.copy(alpha = p.third * 1.6f),
                topLeft = Offset(p.first * this.size.width, p.second * this.size.height), size = androidx.compose.ui.geometry.Size(2f, 2f))
        }
    }
}

/** A leather card on the desk. */
fun Modifier.card(radius: Dp = 16.dp) = this.clip(RoundedCornerShape(radius)).background(Q.card).border(1.dp, Q.line, RoundedCornerShape(radius))

/** The big gold button. */
@Composable
fun GoldButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().heightIn(min = 54.dp).clip(RoundedCornerShape(16.dp))
        .background(Brush.verticalGradient(listOf(Q.gold, Q.goldDeep))).clickable(onClick = onClick)
        .semantics { role = Role.Button }, contentAlignment = Alignment.Center) {
        Text(text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, color = Q.onGold, maxLines = 1)
    }
}

/** A round seal with the person's initial. */
@Composable
fun Monogram(name: String, size: Dp = 32.dp) {
    Box(Modifier.size(size).clip(CircleShape).background(Color(0xFF2E2621)).border(1.dp, Color(0xFF4A403A), CircleShape),
        contentAlignment = Alignment.Center) {
        Text(initial(name), style = Q.serif((size.value * 0.45f).sp, FontWeight.SemiBold), color = Q.gold)
    }
}

/** The initial of the family name where there is one ("Albert Einstein" → E), else the first letter. */
fun initial(name: String): String {
    // "Augustine of Hippo", "Catherine of Siena": the name before "of" is the one people know.
    val base = name.split(" of ").first()
    val parts = base.split(" ").filter { it.isNotEmpty() && it !in listOf("Jr.", "Sr.", "II", "III", "of", "the", "de", "von", "van") }
    val pick = if (parts.size > 1) parts.last() else parts.firstOrNull() ?: name
    return pick.firstOrNull()?.uppercase() ?: "?"
}

fun categoryIcon(category: String) = when (category) {
    "Literature" -> "📚"; "Speech" -> "🎤"; "Philosophy" -> "🧠"; "Science" -> "🔬"; "Business" -> "💼"
    "Sports" -> "🏅"; "Film" -> "🎬"; "Music" -> "🎵"; "Art" -> "🎨"; "Activism" -> "✊"; else -> "📜"
}
