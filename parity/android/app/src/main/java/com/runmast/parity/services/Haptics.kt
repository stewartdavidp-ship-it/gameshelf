package com.runmast.parity.services

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Every vibration Parity makes, in one place, with the same names as the iPhone app (Haptics.swift): lifting a tile, the
 * detent over a square it can take, the bump when it springs back, and the crisp-or-flat tick that says whether a move took
 * you closer to home. Phones with Android's richer effects (most from 2020 on) get composed effects that feel like the
 * iPhone's; older phones get Android's built-in clicks.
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

    /** Picking up a tile, or tapping to pick it. */
    fun lift() = compose(listOf(Triple(Composition.PRIMITIVE_TICK, 0.6f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Dragging over a square the tile can take. */
    fun detent() = compose(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.5f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** Let go somewhere it can't go: it springs back. */
    fun bump() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.45f, 0))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** A tile with nowhere to go, or a tap that does nothing yet. */
    fun nudge() = compose(listOf(Triple(Composition.PRIMITIVE_LOW_TICK, 0.4f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A move that took you closer to home: crisp and bright. */
    fun closer() = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.9f, 0))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** A move that took you further away: flat and dull. */
    fun further() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.55f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** One step along your path (undo, redo). */
    fun scrub() = compose(listOf(Triple(Composition.PRIMITIVE_TICK, 0.45f, 0))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A hint: two quick taps, one per tile. */
    fun hint() = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.6f, 0), Triple(Composition.PRIMITIVE_CLICK, 0.6f, 110))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** One tile clicking home in the solve cascade, rising from 1 to 9. */
    fun homeTick(i: Int) = compose(listOf(Triple(Composition.PRIMITIVE_CLICK, 0.45f + i * 0.06f, 0))) {}
    /** Home: a swell, then a bright burst. */
    fun win() = compose(listOf(Triple(Composition.PRIMITIVE_QUICK_RISE, 0.8f, 0), Triple(Composition.PRIMITIVE_CLICK, 1f, 60),
        Triple(Composition.PRIMITIVE_CLICK, 0.88f, 100), Triple(Composition.PRIMITIVE_CLICK, 0.76f, 70),
        Triple(Composition.PRIMITIVE_CLICK, 0.64f, 80), Triple(Composition.PRIMITIVE_CLICK, 0.52f, 120))) {
        oneShot(longArrayOf(0, 40, 60, 25, 40, 25), intArrayOf(0, 120, 0, 255, 0, 200))
    }
    /** The answer finished playing: one soft thump. */
    fun shown() = compose(listOf(Triple(Composition.PRIMITIVE_THUD, 0.7f, 0))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }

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

    /** Android's built-in effects (Android 10 on); on Android 9 a short pulse of about the same weight. */
    private fun predefined(id: Int) {
        val v = vibrator ?: return
        if (Build.VERSION.SDK_INT >= 29) { v.vibrate(VibrationEffect.createPredefined(id)); return }
        when (id) {
            VibrationEffect.EFFECT_DOUBLE_CLICK -> oneShot(longArrayOf(0, 20, 90, 20), intArrayOf(0, 160, 0, 160))
            VibrationEffect.EFFECT_HEAVY_CLICK -> v.vibrate(VibrationEffect.createOneShot(30, 255))
            VibrationEffect.EFFECT_CLICK -> v.vibrate(VibrationEffect.createOneShot(20, 160))
            else -> v.vibrate(VibrationEffect.createOneShot(10, 90))
        }
    }

    private fun oneShot(timings: LongArray, amps: IntArray) {
        val v = vibrator ?: return
        v.vibrate(if (v.hasAmplitudeControl()) VibrationEffect.createWaveform(timings, amps, -1) else VibrationEffect.createWaveform(timings, -1))
    }
}
