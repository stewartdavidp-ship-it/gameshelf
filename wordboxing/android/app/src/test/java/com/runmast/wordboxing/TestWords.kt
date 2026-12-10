package com.runmast.wordboxing

import com.runmast.wordboxing.engine.Words
import java.io.File

/** The word file the app packs (wordboxing/ios/App/App/wordboxing-words.json), loaded once for the unit tests. */
object TestWords {
    private var loaded = false
    @Synchronized fun load() {
        if (loaded) return
        Words.shared = File(System.getProperty("wordboxing.words")!!).inputStream().use(Words::load)
        loaded = true
    }
}
