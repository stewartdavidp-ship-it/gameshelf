package com.runmast.quotle.services

import android.content.Context
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.Locale

/**
 * Reads the quote aloud (hold the quote), with the phone's own text-to-speech. No permission needed; nothing leaves the phone.
 * The speech engine starts only on the first hold, never at launch.
 *
 * [silent] (debug builds only, the quotleSilent switch): the tap test holds the quote on a shared build Mac, and nobody there
 * should hear it. The state still flips, so the test can see the hold worked.
 */
class Voice(private val context: Context, private val silent: Boolean, private val onStart: () -> Unit = {}) {
    var speaking by mutableStateOf(false); private set
    private var tts: TextToSpeech? = null
    private var ready = false
    private var pending: String? = null

    fun toggle(text: String) {
        if (silent) { speaking = !speaking; return }
        if (speaking) { tts?.stop(); speaking = false; return }
        speaking = true
        onStart()
        if (ready) speak(text) else {
            pending = text
            if (tts == null) tts = TextToSpeech(context.applicationContext) { status ->
                ready = status == TextToSpeech.SUCCESS
                if (!ready) { speaking = false; return@TextToSpeech }
                tts?.language = Locale.US
                tts?.setSpeechRate(0.92f)
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) { speaking = false }
                    @Deprecated("Deprecated in Java") override fun onError(id: String?) { speaking = false }
                    override fun onStop(id: String?, interrupted: Boolean) { speaking = false }
                })
                pending?.let { speak(it) }; pending = null
            }
        }
    }

    private fun speak(text: String) { tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "quote") }

    fun stop() { tts?.stop(); speaking = false }

    fun shutdown() { tts?.shutdown(); tts = null; ready = false }
}
