package com.runmast.rungs

import android.app.Application
import com.runmast.rungs.engine.PuzzleBook
import com.runmast.rungs.services.PuzzleUpdates
import com.runmast.rungs.services.Reminders

class RungsApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        PuzzleBook.shared = PuzzleUpdates.startingBook(this)
        Reminders.createChannel(this)
    }
}
