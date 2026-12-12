package com.runmast.wordboxing.services

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Every vibration Word Boxing makes, in one place, with the same names as the iPhone app (Haptics.swift). Phones with
 * Android's richer effects (most from 2020 on) get composed effects that feel like the iPhone's; older phones get Android's
 * built-in clicks.
 */
class Haptics(context: Context, private val enabled: () -> Boolean) {
    private val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
        (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION") context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }
    private val rich = Build.VERSION.SDK_INT >= 30 && vibrator?.areAllPrimitivesSupported(
        Composition.PRIMITIVE_CLICK, Composition.PRIMITIVE_TICK, Composition.PRIMITIVE_THUD,
        Composition.PRIMITIVE_QUICK_RISE, Composition.PRIMITIVE_LOW_TICK, Composition.PRIMITIVE_SLOW_RISE) == true

    /** A key on the keyboard. */
    fun key() = play(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.5f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Picking an option. */
    fun tick() = play(listOf(Triple(Composition.PRIMITIVE_TICK, 0.6f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Not allowed: not a word, a letter already tried, a full row. */
    fun nope() = play(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.8f, 0), Triple(Composition.PRIMITIVE_LOW_TICK, 0.8f, 70))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** A jab that lands: one heavy thump per tile uncovered. */
    fun landed(tiles: Int) = play((0 until tiles.coerceIn(1, 5)).map { Triple(Composition.PRIMITIVE_THUD, 1f, if (it == 0) 0 else 90) }) {
        predefined(VibrationEffect.EFFECT_HEAVY_CLICK)
    }
    /** A miss: a soft whiff. */
    fun whiff() = play(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.4f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Their jab lands on your word: a double thud. */
    fun hitTaken() = play(listOf(Triple(Composition.PRIMITIVE_THUD, 0.9f, 0), Triple(Composition.PRIMITIVE_THUD, 0.7f, 90))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** Your turn: one tap. */
    fun yourTurn() = play(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.6f, 0))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** The bell: three quick taps at a round's start. */
    fun bell() = play(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.8f, 0), Triple(Composition.PRIMITIVE_CLICK, 0.8f, 100),
        Triple(Composition.PRIMITIVE_CLICK, 0.8f, 100))) { predefined(VibrationEffect.EFFECT_DOUBLE_CLICK) }
    /** Losing a round: one low tap. */
    fun lowTap() = play(listOf(Triple(Composition.PRIMITIVE_THUD, 0.35f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Hold to throw: a ramp that tightens as the bar fills. */
    fun holdStart() = play(listOf(Triple(Composition.PRIMITIVE_SLOW_RISE, 0.7f, 0))) {}
    fun holdCancel() { if (enabled()) vibrator?.cancel() }
    /** The hold fills: a hard snap. */
    fun holdSnap() = play(listOf(Triple(Composition.PRIMITIVE_CLICK, 1f, 0))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** A knockout: a swell, then a burst. */
    fun knockout() = play(listOf(Triple(Composition.PRIMITIVE_QUICK_RISE, 0.8f, 0), Triple(Composition.PRIMITIVE_CLICK, 1f, 60),
        Triple(Composition.PRIMITIVE_CLICK, 0.8f, 90), Triple(Composition.PRIMITIVE_CLICK, 0.6f, 90))) {
        oneShot(longArrayOf(0, 40, 60, 25, 40, 25), intArrayOf(0, 120, 0, 255, 0, 200))
    }

    private fun play(parts: List<Triple<Int, Float, Int>>, fallback: () -> Unit) {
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

    /** A predefined effect: from Android 10 (API 29) only. On Android 9 a short buzz of about the same strength stands in. */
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
