package com.runmast.rungs.services

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Every vibration Rungs makes, in one place, with the same names as the iPhone app (Haptics.swift). Phones with Android's
 * richer effects (most from 2020 on) get composed effects that feel like the iPhone's; older phones get Android's built-in
 * clicks, then plain buzzes. Off in Settings, or with the debug switch for silent test runs, nothing plays.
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

    private fun p(id: Int, scale: Float, delay: Int = 0) = Triple(id, scale, delay)

    /** A word picked up (tapped or lifted to drag). */
    fun select() = compose(listOf(p(Composition.PRIMITIVE_TICK, 0.6f))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A pair landing on a rung: a solid clack. */
    fun land() = compose(listOf(p(Composition.PRIMITIVE_CLICK, 0.9f))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** A lifted rung passing another, like a detent. */
    fun detent() = compose(listOf(p(Composition.PRIMITIVE_TICK, 0.45f))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** A rung taken apart, or words flipped. */
    fun soft() = compose(listOf(p(Composition.PRIMITIVE_CLICK, 0.5f))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** A tap that can't do anything yet. */
    fun nudge() = compose(listOf(p(Composition.PRIMITIVE_LOW_TICK, 0.5f))) { predefined(VibrationEffect.EFFECT_TICK) }
    /** The hold-to-hint ring filling: a faint tick at each third. */
    fun charge(step: Int) = compose(listOf(p(Composition.PRIMITIVE_LOW_TICK, 0.3f + 0.2f * step))) {}
    /** The hint landing. */
    fun reveal() = compose(listOf(p(Composition.PRIMITIVE_THUD, 1f))) { predefined(VibrationEffect.EFFECT_HEAVY_CLICK) }
    /** Climbing: one firm tap per right pair, a little stronger each rung up. */
    fun rungRight(rung: Int) = compose(listOf(p(Composition.PRIMITIVE_CLICK, 0.6f + 0.13f * rung))) { predefined(VibrationEffect.EFFECT_CLICK) }
    /** Climbing: a wrong pair cracks with a sharp double buzz. */
    fun rungWrong() = compose(listOf(p(Composition.PRIMITIVE_THUD, 0.8f), p(Composition.PRIMITIVE_THUD, 0.6f, 70))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** All pairs right but not the order: a short warning. */
    fun notYet() = compose(listOf(p(Composition.PRIMITIVE_LOW_TICK, 0.8f), p(Composition.PRIMITIVE_LOW_TICK, 0.6f, 90))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** The hidden ladder named: a bright double tap. */
    fun named() = compose(listOf(p(Composition.PRIMITIVE_CLICK, 0.8f), p(Composition.PRIMITIVE_CLICK, 1f, 80))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** A wrong ladder guess (free). */
    fun wrong() = compose(listOf(p(Composition.PRIMITIVE_THUD, 0.7f), p(Composition.PRIMITIVE_LOW_TICK, 0.7f, 90))) {
        predefined(VibrationEffect.EFFECT_DOUBLE_CLICK)
    }
    /** Climbed: a rising run of taps up the ladder, then a long swell. */
    fun win() = compose(listOf(p(Composition.PRIMITIVE_CLICK, 0.5f), p(Composition.PRIMITIVE_CLICK, 0.65f, 90),
        p(Composition.PRIMITIVE_CLICK, 0.8f, 90), p(Composition.PRIMITIVE_CLICK, 1f, 90), p(Composition.PRIMITIVE_QUICK_RISE, 0.9f, 120))) {
        oneShot(longArrayOf(0, 25, 65, 25, 65, 25, 65, 30, 100, 180), intArrayOf(0, 120, 0, 160, 0, 200, 0, 255, 0, 200))
    }
    /** The game is lost: two low thumps. */
    fun lose() = compose(listOf(p(Composition.PRIMITIVE_THUD, 0.9f), p(Composition.PRIMITIVE_THUD, 0.6f, 220))) {
        oneShot(longArrayOf(0, 60, 160, 50), intArrayOf(0, 255, 0, 150))
    }

    private fun compose(parts: List<Triple<Int, Float, Int>>, fallback: () -> Unit) {
        val v = vibrator ?: return
        if (!enabled() || !v.hasVibrator()) return
        if (rich && Build.VERSION.SDK_INT >= 30) {
            val c = VibrationEffect.startComposition()
            for ((prim, scale, delay) in parts) c.addPrimitive(prim, scale.coerceIn(0f, 1f), delay)
            v.vibrate(c.compose())
        } else {
            fallback()
        }
    }

    /** Android 10+ has the system's own click effects; Android 9 gets a short pulse instead. */
    private fun predefined(id: Int) {
        val v = vibrator ?: return
        if (Build.VERSION.SDK_INT >= 29) v.vibrate(VibrationEffect.createPredefined(id))
        else v.vibrate(VibrationEffect.createOneShot(if (id == VibrationEffect.EFFECT_HEAVY_CLICK) 30L else 15L, VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private fun oneShot(timings: LongArray, amps: IntArray) {
        val v = vibrator ?: return
        v.vibrate(if (v.hasAmplitudeControl()) VibrationEffect.createWaveform(timings, amps, -1) else VibrationEffect.createWaveform(timings, -1))
    }
}
