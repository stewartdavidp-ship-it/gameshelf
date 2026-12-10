package com.runmast.wordboxing

import android.app.Application
import com.runmast.wordboxing.engine.Words

class WordBoxingApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Words.shared = assets.open("wordboxing-words.json").use(Words::load)
    }
}
