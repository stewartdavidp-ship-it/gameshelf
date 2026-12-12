package com.runmast.parity.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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

/** Parity's look, the same as the iPhone app's (Theme.swift): the website's deep navy, slab numerals, one color per pair that adds up to 10. */
object PColors {
    val bg = Color(0xFF0A1720)
    val bgDeep = Color(0xFF061018)
    val panel = Color(0xFF102330)
    val line = Color(0xFF22394A)
    val ink = Color(0xFFE3EDF2)
    val muted = Color(0xFF8FA8B6)
    val ok = Color(0xFF5BC49A)
    val okDeep = Color(0xFF2F7F62)
    val accent = Color(0xFFE8805F)
    val tileTop = Color(0xFF1C3341)
    val tileBottom = Color(0xFF13242F)
    val tileEdge = Color(0xFF2B4657)
    val tileBase = Color(0xFF081219)
    val boardBg = Color(0xFF0D1E29)
    val track = Color(0xFF132A38)
    val parLine = Color(0xFF2F5A72)
    val sheet = Color(0xFF0C1B25)

    /** 1 and 9, 2 and 8, 3 and 7, 4 and 6 share a color; the 5, with no partner, is ivory. */
    fun pair(n: Int): Color = when (minOf(n, 10 - n)) {
        1 -> Color(0xFFF08A6B)
        2 -> Color(0xFF4CC3B3)
        3 -> Color(0xFFF0BE55)
        4 -> Color(0xFFA894F0)
        else -> Color(0xFFF3E7C7)
    }
}

fun numeral(size: TextUnit) = TextStyle(fontFamily = FontFamily.Serif, fontWeight = FontWeight.Bold, fontSize = size)
fun label(size: TextUnit) = TextStyle(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.SemiBold, fontSize = size)

@Composable
fun ParityTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = PColors.ok, onPrimary = Color(0xFF06231A), secondary = PColors.accent,
            background = PColors.bg, surface = PColors.sheet, surfaceContainerHigh = Color(0xFF15303F),
            surfaceContainer = PColors.panel, surfaceContainerHighest = Color(0xFF1A3646),
            onSurface = PColors.ink, onSurfaceVariant = PColors.muted, onBackground = PColors.ink,
        ),
        content = content,
    )
}

/** The background: deep navy with a faint glow from the top. */
@Composable
fun ParityBackground(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    Box(
        modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(PColors.bg, PColors.bgDeep)))
            .background(Brush.radialGradient(listOf(Color(0x472F5A72), Color.Transparent), center = Offset(540f, -120f), radius = 1400f)),
        content = content,
    )
}

/** A rounded panel. */
fun Modifier.panel(radius: Dp = 18.dp) =
    this.clip(RoundedCornerShape(radius)).background(PColors.panel).border(1.dp, PColors.line, RoundedCornerShape(radius))

/** A big, thumb-sized button. */
@Composable
fun BigButton(text: String, modifier: Modifier = Modifier, primary: Boolean = false, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().heightIn(min = 54.dp).clip(RoundedCornerShape(16.dp))
        .background(if (primary) PColors.ok else PColors.panel)
        .border(1.dp, if (primary) PColors.ok else PColors.line, RoundedCornerShape(16.dp))
        .clickable(onClick = onClick).semantics { role = Role.Button }, contentAlignment = Alignment.Center) {
        Text(text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = if (primary) Color(0xFF06231A) else PColors.ink,
            modifier = Modifier.padding(horizontal = 12.dp))
    }
}

@Composable
fun BigRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) =
    Row(modifier.fillMaxWidth(), horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(10.dp), content = content)
