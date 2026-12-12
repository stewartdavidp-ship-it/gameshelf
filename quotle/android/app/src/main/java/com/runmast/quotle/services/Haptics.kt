package com.runmast.quotle.services

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Every vibration Quotle makes, in one place, with the same names as the iPhone app (Haptics.swift) so every game in the
 * shelf shares one vocabulary. Phones with Android's richer effects (most from 2020 on) get composed effects that feel like
 * the iPhone's; older phones get Android's built-in clicks, then plain buzzes.
 */
class Haptics(context: Context, private val enabled: () -> Boolean) {
    private val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
        (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION") context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }
    private val rich = Build.VERSION.SDK_INT >= 30 && vibrator?.areAllPrimitivesSupported(
        Composition.PRIMITIVE_CLICK, Composition.PRIMITIVE_TICK, Composition.PRIMITIVE_THUD,
        Composition.PRIMITIVE_QUICK_RISE, Composition.PRIMITIVE_LOW_TICK) == true

    /** Moving through a list, a page of the tutorial, a picked name. */
    fun select() = compose(listOf(Triple(Composition.PRIMITIVE_TICK, 0.6f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Sending a guess; starting to read aloud. */
    fun pick() = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.8f, 0))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** A tap that does nothing yet. */
    fun nudge() = compose(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.5f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** The hold-to-spend ring filling: a faint tick at each third. */
    fun charge(step: Int) = compose(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.3f + 0.2f * step, 0))) {}
    /** A quill spent. */
    fun spend() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 1f, 0))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** One word of the quote inking in. */
    fun tick(i: Int) = compose(listOf(Triple(Composition.PRIMITIVE_TICK, maxOf(0.25f, 0.55f - i * 0.015f), 0))) {}
    /** A clue tile turning over: a solid thump when it matches, a light tap when it doesn't. */
    fun clue(match: Boolean) = if (match) compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.85f, 0))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
        else compose(listOf(Triple(Composition.PRIMITIVE_TICK, 0.45f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A wrong guess. */
    fun wrong() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.8f, 0), Triple(Composition.PRIMITIVE_THUD, 0.6f, 90))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** "Popular mix-up!": two knocks, like at a door. */
    fun mixup() = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.9f, 0), Triple(Composition.PRIMITIVE_CLICK, 0.9f, 160))) {
        oneShot(longArrayOf(0, 30, 130, 30), intArrayOf(0, 230, 0, 230))
    }
    /** The right person: a swell, then a bright burst (a first-try win adds a second one). */
    fun win(firstTry: Boolean = false) {
        val parts = mutableListOf(Triple(Composition.PRIMITIVE_QUICK_RISE, 0.8f, 0), Triple(Composition.PRIMITIVE_CLICK, 1f, 60),
            Triple(Composition.PRIMITIVE_CLICK, 0.88f, 100), Triple(Composition.PRIMITIVE_CLICK, 0.76f, 70),
            Triple(Composition.PRIMITIVE_CLICK, 0.64f, 80), Triple(Composition.PRIMITIVE_CLICK, 0.52f, 120))
        if (firstTry) parts += listOf(Triple(Composition.PRIMITIVE_CLICK, 1f, 160), Triple(Composition.PRIMITIVE_CLICK, 0.8f, 60),
            Triple(Composition.PRIMITIVE_CLICK, 0.6f, 60))
        compose(parts) { oneShot(longArrayOf(0, 40, 60, 25, 40, 25), intArrayOf(0, 120, 0, 255, 0, 200)) }
    }
    /** Not this time: one low buzz. */
    fun lose() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.9f, 0), Triple(Composition.PRIMITIVE_THUD, 0.6f, 220))) {
        oneShot(longArrayOf(0, 60, 160, 50), intArrayOf(0, 255, 0, 150))
    }

    private fun compose(parts: List<Triple<Int, Float, Int>>, fallback: () -> Unit) {
        val v = vibrator ?: return
        if (!enabled() || !v.hasVibrator()) return
        if (rich && Build.VERSION.SDK_INT >= 30) {
            val c = VibrationEffect.startComposition()
            for ((p, scale, delay) in parts) c.addPrimitive(p, scale.coerceIn(0f, 1f), delay)
            v.vibrate(c.compose())
        } else {
            fallback()
        }
    }

    /** Android's built-in clicks (Android 10 on); Android 9 has none, so it gets a short buzz of about the same weight. */
    private fun predefined(id: Int) {
        val v = vibrator ?: return
        if (Build.VERSION.SDK_INT >= 29) { v.vibrate(VibrationEffect.createPredefined(id)); return }
        val (ms, amp) = when (id) {
            VibrationEffect.EFFECT_TICK -> 10L to 80
            VibrationEffect.EFFECT_HEAVY_CLICK -> 30L to 255
            VibrationEffect.EFFECT_DOUBLE_CLICK -> return oneShot(longArrayOf(0, 20, 60, 20), intArrayOf(0, 200, 0, 200))
            else -> 20L to 180
        }
        v.vibrate(if (v.hasAmplitudeControl()) VibrationEffect.createOneShot(ms, amp) else VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private fun oneShot(timings: LongArray, amps: IntArray) {
        val v = vibrator ?: return
        v.vibrate(if (v.hasAmplitudeControl()) VibrationEffect.createWaveform(timings, amps, -1) else VibrationEffect.createWaveform(timings, -1))
    }
}
