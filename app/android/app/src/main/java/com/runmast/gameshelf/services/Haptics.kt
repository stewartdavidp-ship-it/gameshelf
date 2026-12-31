package com.runmast.gameshelf.services

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/** Game Shelf's few vibrations, with the iPhone app's names (Haptics.swift). Off with the switch in More. */
class Haptics(context: Context, private val enabled: () -> Boolean) {
    private val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
        (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION") context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }
    private val rich = Build.VERSION.SDK_INT >= 30 && vibrator?.areAllPrimitivesSupported(
        Composition.PRIMITIVE_CLICK, Composition.PRIMITIVE_TICK, Composition.PRIMITIVE_LOW_TICK, Composition.PRIMITIVE_QUICK_RISE) == true

    /** Many tablets can't vibrate; then there's no switch for it in More. */
    val available get() = vibrator?.hasVibrator() == true

    /** A tab, a chip, a toggle. */
    fun select() = compose(listOf(Triple(Composition.PRIMITIVE_TICK, 0.6f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A result arrived from a game: one rising tap per game. */
    fun arrived(i: Int) = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, minOf(1f, 0.55f + 0.12f * i), 0))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** The shelf's goal is met, or a streak milestone. */
    fun milestone() = compose(listOf(Triple(Composition.PRIMITIVE_QUICK_RISE, 0.8f, 0), Triple(Composition.PRIMITIVE_CLICK, 1f, 60),
        Triple(Composition.PRIMITIVE_CLICK, 0.8f, 90))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** A paste logged. */
    fun logged() = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.7f, 0), Triple(Composition.PRIMITIVE_CLICK, 0.9f, 70))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** A paste with nothing in it. */
    fun nothing() = compose(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.7f, 0), Triple(Composition.PRIMITIVE_LOW_TICK, 0.7f, 70))) {
        predefined(VibrationEffect.EFFECT_TICK)
    }

    private fun compose(parts: List<Triple<Int, Float, Int>>, fallback: () -> Unit) {
        val v = vibrator ?: return
        if (!enabled() || !v.hasVibrator()) return
        if (rich && Build.VERSION.SDK_INT >= 30) {
            val c = VibrationEffect.startComposition()
            for ((p, scale, delay) in parts) c.addPrimitive(p, scale.coerceIn(0f, 1f), delay)
            v.vibrate(c.compose())
        } else fallback()
    }

    /** The system's own effect from Android 10 (API 29); before that (minSdk 28) a short buzz shaped like it. */
    private fun predefined(id: Int) {
        val v = vibrator ?: return
        if (Build.VERSION.SDK_INT >= 29) { v.vibrate(VibrationEffect.createPredefined(id)); return }
        val (ms, amp) = when (id) {
            VibrationEffect.EFFECT_TICK -> 10L to 80
            VibrationEffect.EFFECT_HEAVY_CLICK -> 30L to 255
            VibrationEffect.EFFECT_DOUBLE_CLICK -> return waveform(longArrayOf(0, 20, 60, 20), intArrayOf(0, 200, 0, 200))
            else -> 20L to 180
        }
        v.vibrate(VibrationEffect.createOneShot(ms, if (v.hasAmplitudeControl()) amp else VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private fun waveform(timings: LongArray, amps: IntArray) {
        val v = vibrator ?: return
        v.vibrate(if (v.hasAmplitudeControl()) VibrationEffect.createWaveform(timings, amps, -1) else VibrationEffect.createWaveform(timings, -1))
    }
}
