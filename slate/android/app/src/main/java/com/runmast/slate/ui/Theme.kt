package com.runmast.slate.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp

/** Slate's look, the same as the iPhone app's (Theme.swift): a dark slate board, chalk letters, sage vowels, gold for "your move". */
object SlateColors {
    val chalk = Color(0xFFF4ECDC)
    val muted = Color(0xFF8F99A6)
    val gold = Color(0xFFF2D48A)
    val goldDeep = Color(0xFFD6B35E)
    val sage = Color(0xFF5E8A61)
    val sageDeep = Color(0xFF4A704F)
    val tile = Color(0xFF3B424D)
    val tileDeep = Color(0xFF2E3840)
    val free = Color(0xFF4D5968)
    val good = Color(0xFF9ED4A3)
    val bad = Color(0xFFD6615C)
    val warn = Color(0xFFA87A4A)
    val card = Color.White.copy(alpha = 0.06f)
    val sheet = Color(0xFF1D2329)
    val onGold = Color(0xFF241C0A)
}

fun letterStyle(size: TextUnit) = TextStyle(fontFamily = FontFamily.SansSerif, fontWeight = FontWeight.Black, fontSize = size)

@Composable
fun SlateTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = SlateColors.gold, onPrimary = SlateColors.onGold, secondary = SlateColors.sage,
            background = Color(0xFF161B20), surface = SlateColors.sheet, surfaceContainerHigh = Color(0xFF262D34),
            surfaceContainer = Color(0xFF20262C), onSurface = SlateColors.chalk, onSurfaceVariant = SlateColors.muted,
            onBackground = SlateColors.chalk,
        ),
        content = content,
    )
}

/** The slate itself: a deep blue-gray gradient with soft light from the corners. */
@Composable
fun SlateBackground(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    Box(
        modifier
            .fillMaxSize()
            .background(Brush.linearGradient(listOf(Color(0xFF1F262E), Color(0xFF161B20), Color(0xFF121619)),
                start = Offset.Zero, end = Offset.Infinite))
            .background(Brush.radialGradient(listOf(Color(0x1F7896AB), Color.Transparent), center = Offset(150f, -40f), radius = 1300f)),
        content = content,
    )
}

fun Modifier.card() = this.clip(RoundedCornerShape(16.dp)).background(SlateColors.card)
