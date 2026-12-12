package com.runmast.wordboxing.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.runmast.wordboxing.engine.Corner

/**
 * The arena, the same as the iPhone app's (Theme.swift): a dark ring under a warm spotlight, red and blue corners lit from the
 * sides, gold for what lands.
 */
object WB {
    val red = Color(0xFFE5484D)
    val blue = Color(0xFF3E8BFF)
    val gold = Color(0xFFF5C451)
    val goldTop = Color(0xFFF6D27A)
    val goldBottom = Color(0xFFE1A93C)
    val goldInk = Color(0xFF2A1A00)
    val ink = Color(0xFFF3EFE6)
    val muted = Color(0xFF98A0AB)
    val ok = Color(0xFF5FD38D)
    val tileTop = Color(0xFF2B2E36)
    val tileBottom = Color(0xFF1F2128)
    val key = Color(0xFF3A3E48)
    val keyUsed = Color(0xFF1F2127)
    val keyGot = Color(0xFF6A5A2A)
    val card = Color.White.copy(alpha = 0.06f)
    val cardLine = Color.White.copy(alpha = 0.08f)
    val sheet = Color(0xFF1B1E26)

    fun corner(c: Corner) = if (c == Corner.red) red else blue

    fun title(size: TextUnit) = TextStyle(fontWeight = FontWeight.Black, fontStyle = FontStyle.Italic, fontSize = size)
    fun text(size: TextUnit, weight: FontWeight = FontWeight.Normal) = TextStyle(fontWeight = weight, fontSize = size)
    fun label(size: TextUnit = 11.sp) = TextStyle(fontWeight = FontWeight.ExtraBold, fontSize = size, letterSpacing = 1.6.sp)
}

@Composable
fun WordBoxingTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = WB.gold, onPrimary = WB.goldInk, secondary = WB.blue, error = WB.red,
            background = Color(0xFF0F1014), surface = WB.sheet, surfaceContainerHigh = Color(0xFF252833),
            surfaceContainer = Color(0xFF1D2029), onSurface = WB.ink, onSurfaceVariant = WB.muted, onBackground = WB.ink,
        ),
        content = content,
    )
}

/** The arena background, behind every screen. */
@Composable
fun Arena(content: @Composable BoxScope.() -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = with(LocalDensity.current) { maxWidth.toPx() }
        val h = with(LocalDensity.current) { maxHeight.toPx() }
        Box(
            Modifier.fillMaxSize()
                .background(Brush.verticalGradient(listOf(Color(0xFF17181D), Color(0xFF0F1014))))
                .background(Brush.radialGradient(listOf(Color(0x21FFECBE), Color.Transparent), center = Offset(w / 2, -0.07f * h), radius = w))
                .background(Brush.radialGradient(listOf(WB.red.copy(alpha = 0.12f), Color.Transparent), center = Offset(-0.1f * w, h), radius = w))
                .background(Brush.radialGradient(listOf(WB.blue.copy(alpha = 0.12f), Color.Transparent), center = Offset(1.1f * w, h), radius = w)),
            content = content,
        )
    }
}
