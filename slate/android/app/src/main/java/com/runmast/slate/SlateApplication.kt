package com.runmast.slate

import android.app.Application
import com.runmast.slate.engine.Lexicon
import com.runmast.slate.services.Reminders

class SlateApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Lexicon.shared = assets.open("slate-words.json").use(Lexicon::load)
        Reminders.createChannel(this)
    }
}
