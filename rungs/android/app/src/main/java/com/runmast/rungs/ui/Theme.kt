package com.runmast.rungs.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.random.Random

/** Rungs' look, the same as the iPhone app's (Theme.swift): a warm wooden ladder at night, walnut tiles, gold for the lit key words. */
object RungsColors {
    val cream = Color(0xFFF3E6CC)
    val muted = Color(0xFF9C9484)
    val gold = Color(0xFFF0B85A)
    val goldDeep = Color(0xFFD4993D)
    val keyGlow = Color(0xFFFFD98A)
    val wood = Color(0xFF7A5430)
    val woodDeep = Color(0xFF5E4026)
    val woodEdge = Color(0xFF3A2617)
    val rail = Color(0xFF8A6138)
    val tile = Color(0xFF2B2A2A)
    val tileDeep = Color(0xFF212020)
    val good = Color(0xFF407A5E)
    val goodDeep = Color(0xFF2E5C45)
    val goodText = Color(0xFF80D1A3)
    val bad = Color(0xFF7A3B2E)
    val badDeep = Color(0xFF5C2B21)
    val badText = Color(0xFFF09987)
    val card = Color.White.copy(alpha = 0.055f)
    val sheet = Color(0xFF1C1B20)
    val ink = Color(0xFF2B1C05)
}

val TitleFont = FontFamily.Serif

@Composable
fun RungsTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = RungsColors.gold, onPrimary = RungsColors.ink, secondary = RungsColors.good,
            background = Color(0xFF121520), surface = RungsColors.sheet, surfaceContainerHigh = Color(0xFF26252B),
            surfaceContainer = Color(0xFF1F1E24), onSurface = RungsColors.cream, onSurfaceVariant = RungsColors.muted,
            onBackground = RungsColors.cream,
        ),
        content = content,
    )
}

/** The night behind the ladder: deep blue fading to black, a warm glow at the top, a few faint fixed stars. */
@Composable
fun NightBackground(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val stars = remember {
        val r = Random(11)
        List(70) { floatArrayOf(r.nextFloat(), r.nextFloat() * 0.75f, 0.4f + r.nextFloat() * 0.9f, 0.15f + r.nextFloat() * 0.45f) }
    }
    val wide = LocalWide.current
    Box(
        modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(Color(0xFF151822), Color(0xFF10121A), Color(0xFF0C0D13))))
            .drawBehind {
                // The lamp above the ladder: where it always was on a phone, and over the middle of a tablet's screen.
                val x = if (wide) size.width / 2 else 540f
                drawRect(Brush.radialGradient(listOf(RungsColors.gold.copy(alpha = 0.11f), Color.Transparent),
                    center = Offset(x, -90f), radius = if (wide) max(1300f, size.width * 0.75f) else 1300f))
            },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            for (s in stars) drawCircle(Color.White.copy(alpha = s[3] * 0.55f), s[2] * density, Offset(s[0] * this.size.width, s[1] * this.size.height))
        }
        content()
    }
}

fun Modifier.card() = this.clip(RoundedCornerShape(16.dp)).background(RungsColors.card)
